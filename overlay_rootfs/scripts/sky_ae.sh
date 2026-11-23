#!/bin/sh
#
# Meter the AE on the clear night sky instead of the whole frame.
# Bright clouds and lights raise the luma of the whole frame and the AE lowers the gain, so the
# rendering of the sky (and the contrast / brightness that suit it) changes with the clouds.
# Every few seconds this reads the luma of the 15x15 AE zones (video aezone), takes the dark zones
# as the sky and gives only them weight in the AE (video aeweight). On a dark sky the gain then
# stays at its cap (video again / dgain); in twilight or moonlight the AE keeps the sky at its target.
#
# sky zones: luma <= the darkest SKY_PCT % of the zones x SKY_RATIO + SKY_MARGIN
#
# AE hunting: the analog gain only takes steps (e.g. 191, 202, 205, 215) and the AE fills the gaps
# with dgain. Between 202 and 205 the AE expects x1.07 but the sensor steps about x1.2, so when the
# wanted gain falls in that gap (cloudy nights) the AE flips between the two steps about once a
# second and the frame brightness swings by 20%. Each cycle samples the gain HUNT_SAMPLES times;
# when again flips between only two values A < B at least HUNT_FLIPS times, in two cycles in a row
# (a single cycle may be the AE moving through several steps after a change), the cap is lowered to B - 1 so
# that dgain makes the fine steps. When dgain under that cap rises to HUNT_RELEASE (x1.41 above A,
# past the real step) or to the dgain cap, the AE wants more gain and the cap is restored.
#
# The status is logged to /media/mmc/sdlog/sky_ae.log every minute (and at start / stop / cap changes):
#   sky_pNN = luma of the percentile zone, threshold, number of sky zones (of 225), brightest zone,
#   gain = total(x256), again, dgain, exposure us, AE luma
#
# usage: sky_ae.sh start|stop|status

PIDFILE=/var/run/sky_ae.pid
# iCamera_app runs in the chroot /atom: its /tmp is /atom/tmp here
ITMP=/atom/tmp
DEFAULT=$ITMP/aeweight.default
STATUS=/tmp/sky_ae.status
LOG=/media/mmc/sdlog/sky_ae.log
LOG_EVERY=60
INTERVAL=${SKY_INTERVAL:-5}
SKY_PCT=${SKY_PCT:-20}
SKY_RATIO=${SKY_RATIO:-1.25}
SKY_MARGIN=${SKY_MARGIN:-4}
# "<cap before> <our cap>" while the again cap is lowered against hunting
CAPFILE=/tmp/sky_ae.cap
HUNT_SAMPLES=${SKY_HUNT_SAMPLES:-10}
HUNT_FLIPS=${SKY_HUNT_FLIPS:-3}
HUNT_RELEASE=${SKY_HUNT_RELEASE:-16}

log() {
  mkdir -p ${LOG%/*}
  echo "$(date +"%Y/%m/%d %H:%M:%S") $*" >> $LOG
}

number() {
  /scripts/cmd "$@" | tr -dc '0-9'
}

# put the again cap back if it is still ours
release_cap() {
  [ -f $CAPFILE ] || return
  read orig cap < $CAPFILE
  rm -f $CAPFILE
  [ "$(number video again)" = "$cap" ] && /scripts/cmd video again $orig > /dev/null
  log "again cap $cap -> $orig: $*"
}

# sample the gain about every 0.2 s; sets GAIN (last sample) and acts on hunting
hunt() {
  res=$(i=0; while [ $i -lt $HUNT_SAMPLES ] ; do
      /scripts/cmd video gain | head -1
      i=$((i + 1))
      usleep 200000
    done | awk '
    NF >= 5 {
      ag = $2; dg = $3; if(dg >= 2147483648) dg -= 4294967296;
      if(n++) { if(ag != last) flips++; } else { lo = hi = ag; }
      if(ag < lo) lo = ag; if(ag > hi) hi = ag;
      if(!(ag in seen)) { seen[ag] = 1; values++; }
      last = ag; line = $0;
    }
    END { if(n) printf("%d %d %d %d %d %s\n", flips, values, lo, hi, dg, line); }')
  [ -z "$res" ] && return
  set -- $res
  flips=$1; values=$2; lo=$3; hi=$4; dg=$5
  shift 5
  pair=
  [ $flips -ge $HUNT_FLIPS -a $values -eq 2 ] && pair="$lo $hi"
  prev=$HUNT_PREV
  HUNT_PREV=$pair
  GAIN="$*"
  agcap=$(number video again)
  [ -z "$agcap" ] && return
  if [ -f $CAPFILE ] ; then
    read orig cap < $CAPFILE
    if [ "$agcap" != "$cap" ] ; then
      # someone else (a preset) set the cap: leave it to them
      rm -f $CAPFILE
      log "again cap $cap -> $agcap set by others"
      return
    fi
    dgcap=$(number video dgain)
    rel=$HUNT_RELEASE
    [ -n "$dgcap" ] && [ $((dgcap - 1)) -lt $rel ] && rel=$((dgcap - 1))
    if [ $dg -ge $rel ] ; then
      release_cap "dgain $dg >= $rel (gain $GAIN)"
      return
    fi
  fi
  if [ -n "$pair" -a "$pair" = "$prev" -a $((hi - 1)) -lt $agcap ] ; then
    cap=$((hi - 1))
    [ -f $CAPFILE ] && read orig x < $CAPFILE || orig=$agcap
    /scripts/cmd video again $cap > /dev/null && echo "$orig $cap" > $CAPFILE
    log "again cap $agcap -> $cap: hunting $lo <-> $hi, $flips flips in $HUNT_SAMPLES samples, twice (gain $GAIN)"
  fi
}

loop() {
  last=
  logged=0
  while true ; do
    GAIN=
    hunt
    if [ "$(/scripts/cmd video aezone)" = "ok" ] ; then
      # the weights file and a status line: threshold, number of sky zones
      awk -v pct=$SKY_PCT -v ratio=$SKY_RATIO -v margin=$SKY_MARGIN -v w=$ITMP/sky_ae.w '
      { for(i = 1; i <= NF; i++) { n++; z[n] = $i; s[n] = $i; } }
      END {
        if(n != 225) exit 1;
        # sort a copy to find the percentile
        for(i = 2; i <= n; i++) for(j = i; j > 1 && s[j - 1] > s[j]; j--) { t = s[j]; s[j] = s[j - 1]; s[j - 1] = t; }
        k = int(n * pct / 100); if(k < 1) k = 1;
        thr = s[k] * ratio + margin;
        sky = 0; line = "";
        for(i = 1; i <= n; i++) {
          v = (z[i] <= thr) ? 8 : 0;
          if(v) sky++;
          # (busybox awk takes "line (...)" for a function call)
          if((i - 1) % 15) line = line " ";
          line = line v;
          if(i % 15 == 0) { print line > w; line = ""; }
        }
        close(w);
        printf("%d %d %d %d\n", s[k], thr, sky, s[n]);
      }' $ITMP/aezone > $STATUS.tmp && {
        cur=$(cat $ITMP/sky_ae.w)
        if [ "$cur" != "$last" ] ; then
          /scripts/cmd video aeweight set /tmp/sky_ae.w > /dev/null && last="$cur"
        fi
        [ -z "$GAIN" ] && GAIN=$(/scripts/cmd video gain | head -1)
        line="sky_p${SKY_PCT},threshold,zones,max=$(tr ' ' ',' < $STATUS.tmp) gain=$(echo $GAIN | tr ' ' ',') again_cap=$(number video again)"
        echo "$(date +"%H:%M:%S") $line" > $STATUS
        now=$(cut -d. -f1 /proc/uptime)
        if [ $((now - logged)) -ge $LOG_EVERY ] ; then
          log "$line aecomp=$(number video aecomp)"
          logged=$now
        fi
      }
    fi
    sleep $INTERVAL
  done
}

case "$1" in
  start)
    [ -f $PIDFILE ] && kill -0 $(cat $PIDFILE) 2> /dev/null && exit 0
    # keep the weights to restore at stop
    [ -f $DEFAULT ] || { /scripts/cmd video aeweight > /dev/null && cp $ITMP/aeweight $DEFAULT; }
    log "start"
    loop < /dev/null > /dev/null 2>&1 &
    echo $! > $PIDFILE
  ;;
  stop)
    [ -f $PIDFILE ] && kill $(cat $PIDFILE) 2> /dev/null
    rm -f $PIDFILE
    release_cap "stop"
    log "stop"
    [ -f $DEFAULT ] && /scripts/cmd video aeweight set /tmp/${DEFAULT##*/} > /dev/null
  ;;
  status)
    [ -f $PIDFILE ] && kill -0 $(cat $PIDFILE) 2> /dev/null && echo running || echo stopped
    cat $STATUS 2> /dev/null
    [ -f $CAPFILE ] && echo "again cap lowered against hunting (before, ours): $(cat $CAPFILE)"
  ;;
  *)
    echo "Usage: $0 {start|stop|status}"
    exit 1
esac
