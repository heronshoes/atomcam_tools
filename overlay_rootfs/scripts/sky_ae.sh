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
# The SKY_BORDER rows / columns at the edge of the frame are left out (weight 0, not in the
# percentile): the wide lens leaves more noise in the corners and city lights often fall there.
#
# AE hunting: the analog gain only takes steps (e.g. 191, 202, 205, 215) and the AE fills the gaps
# with dgain. Between 202 and 205 the AE expects x1.07 but the sensor steps about x1.2, so when the
# wanted gain falls in that gap (cloudy nights) the AE flips between the two steps about once a
# second and the frame brightness swings by 20%. Each cycle samples the gain HUNT_SAMPLES times;
# when again flips between only two values A < B at least HUNT_FLIPS times, in two cycles in a row
# (a single cycle may be the AE moving through several steps after a change), the cap is lowered to B - 1 so
# that dgain makes the fine steps. When dgain under that cap rises to HUNT_RELEASE (x1.41 above A,
# past the real step) or to the dgain cap, the AE wants more gain and the cap is restored.
# The pair A B is kept in PAIRFILE (it belongs to the sensor, so it holds across nights). Once known,
# the cap is lowered as soon as a sample is at the edge of the gap (again B with dgain <= HUNT_NEAR,
# or again A with dgain within B - A +- HUNT_NEAR), before the AE starts flipping. (A with a larger
# dgain is the AE asking for more than B really gives, e.g. right after a release: no cap then.)
#
# cont: the best cont keeps the floor of the clear sky just above black. It follows the sky luma
# (before cont / bri), so cont is set from SKY_CONT_TABLE "luma:cont ..." (linear between the points,
# the end values outside), held within SKY_CONT_MIN..SKY_CONT_MAX. The luma is that of the darkest
# SKY_CONT_PCT % of the zones inside the border (p3): the clear sky, also in the gaps
# between clouds lit by the town (p20 would be the clouds there and push the gaps to black).
# The luma is smoothed over about a minute; cont moves by 1 per cycle once it is 2 or more away,
# until it reaches the value.
# The table and its limits are in /etc/sky_ae.conf (how they were found is noted there); without a
# table the cont is left alone. If someone else (a preset, a test) changes cont, the control stops
# until the next start (a start while the loop is running resumes it, taking the cont then as the
# cont from before); stop puts back the cont from before the start if it is still ours.
# SKY_CONT=off turns it off.
#
# Settings (shell) are read at start from /etc/sky_ae.conf, then /media/mmc/sky_ae.conf, which
# overrides it (e.g. SKY_CONT=off or another SKY_CONT_TABLE) and holds across firmware updates.
#
# The status is logged to /media/mmc/sdlog/sky_ae.log every minute (and at start / stop / cap changes):
#   sky_pNN = luma of the percentile zone, threshold, number of sky zones (of those inside the border),
#   brightest zone inside the border, luma for the cont,
#   gain = total(x256), again, dgain, exposure us, AE luma, cont = now / target
# While ZONEFLAG exists, every cycle also appends to ZONELOG_YYYYMMDD.log (for tuning, ~0.5 MB/h):
#   HH:MM:SS total again dgain exposure_us luma cont bri zone(0,0) zone(1,0) .. zone(14,14)
#
# usage: sky_ae.sh start|stop|status

CONFS="/etc/sky_ae.conf /media/mmc/sky_ae.conf"
for f in $CONFS ; do
  [ -f $f ] && . $f
done
PIDFILE=/var/run/sky_ae.pid
# iCamera_app runs in the chroot /atom: its /tmp is /atom/tmp here
ITMP=/atom/tmp
DEFAULT=$ITMP/aeweight.default
STATUS=/tmp/sky_ae.status
LOG=/media/mmc/sdlog/sky_ae.log
LOG_EVERY=60
ZONEFLAG=/media/mmc/sdlog/sky_ae.zonelog
ZONELOG=/media/mmc/sdlog/sky_ae_zones
INTERVAL=${SKY_INTERVAL:-5}
SKY_PCT=${SKY_PCT:-20}
SKY_RATIO=${SKY_RATIO:-1.25}
SKY_MARGIN=${SKY_MARGIN:-4}
SKY_BORDER=${SKY_BORDER:-2}
# "<cap before> <our cap>" while the again cap is lowered against hunting
CAPFILE=/tmp/sky_ae.cap
HUNT_SAMPLES=${SKY_HUNT_SAMPLES:-10}
HUNT_FLIPS=${SKY_HUNT_FLIPS:-3}
HUNT_RELEASE=${SKY_HUNT_RELEASE:-16}
HUNT_NEAR=${SKY_HUNT_NEAR:-1}
# known hunting pairs "A B", one per line
PAIRFILE=/media/mmc/sdlog/sky_ae.pairs
SKY_CONT=${SKY_CONT:-on}
SKY_CONT_MIN=${SKY_CONT_MIN:-0}
SKY_CONT_MAX=${SKY_CONT_MAX:-255}
SKY_CONT_PCT=${SKY_CONT_PCT:-3}
# "<cont before start> <our cont>" while the cont control runs
CONTFILE=/tmp/sky_ae.cont
# exists while the cont control is stopped because others changed cont; start removes it to resume
CONTSTOP=/tmp/sky_ae.contstop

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

# put cont back if it is still ours
release_cont() {
  [ -f $CONTFILE ] || return
  read orig ours < $CONTFILE
  rm -f $CONTFILE
  [ "$(number video cont)" = "$ours" ] && /scripts/cmd video cont $orig > /dev/null
  log "cont $ours -> $orig: $*"
}

# cont from the sky luma ($1), smoothed here; sets CONT_NOW / CONT_TARGET for the status line
cont_control() {
  CONT_NOW=$(number video cont); CONT_TARGET=
  if [ -n "$CONT_STOPPED" -a ! -f $CONTSTOP ] ; then
    # start was called again: resume, with the cont now as the one from before
    CONT_STOPPED=; SKY_CONT=on; CONT_SET=
    log "cont control resumes by start"
  fi
  [ "$SKY_CONT" = "on" -a -n "$SKY_CONT_TABLE" -a -n "$CONT_NOW" -a -n "$1" ] || return
  if [ -z "$CONT_SET" ] ; then
    CONT_SET=$CONT_NOW
    LX64=$(($1 * 64))
    echo "$CONT_NOW $CONT_SET" > $CONTFILE
    log "cont control: from $CONT_NOW, table $SKY_CONT_TABLE, $SKY_CONT_MIN..$SKY_CONT_MAX"
  fi
  if [ "$CONT_NOW" != "$CONT_SET" ] ; then
    log "cont $CONT_SET -> $CONT_NOW set by others: cont control stops"
    rm -f $CONTFILE
    touch $CONTSTOP
    CONT_STOPPED=1
    SKY_CONT=off
    return
  fi
  # about 1 minute: 1/8 per cycle
  LX64=$((LX64 + ($1 * 64 - LX64) / 8))
  CONT_TARGET=$(awk -v p=$LX64 -v t="$SKY_CONT_TABLE" -v lo=$SKY_CONT_MIN -v hi=$SKY_CONT_MAX 'BEGIN {
    p /= 64; n = split(t, a, " ");
    for(i = 1; i <= n; i++) { split(a[i], b, ":"); x[i] = b[1]; y[i] = b[2]; }
    if(p <= x[1]) v = y[1];
    else if(p >= x[n]) v = y[n];
    else for(i = 1; i < n; i++) if(p <= x[i + 1]) { v = y[i] + (y[i + 1] - y[i]) * (p - x[i]) / (x[i + 1] - x[i]); break; }
    v = int(v + 0.5); if(v < lo) v = lo; if(v > hi) v = hi;
    print v;
  }')
  [ -z "$CONT_TARGET" ] && return
  d=$((CONT_TARGET - CONT_NOW))
  if [ $d -ge 2 -o $d -le -2 ] || [ -n "$CONT_MOVING" -a $d -ne 0 ] ; then
    [ $d -gt 0 ] && new=$((CONT_NOW + 1)) || new=$((CONT_NOW - 1))
    if /scripts/cmd video cont $new > /dev/null ; then
      CONT_SET=$new; CONT_NOW=$new; CONT_MOVING=1
      read orig x < $CONTFILE; echo "$orig $new" > $CONTFILE
    fi
  else
    CONT_MOVING=
  fi
}

# sample the gain about every 0.2 s; sets GAIN (last sample) and acts on hunting
hunt() {
  res=$(i=0; while [ $i -lt $HUNT_SAMPLES ] ; do
      /scripts/cmd video gain | head -1
      i=$((i + 1))
      usleep 200000
    done | awk -v pairs="$(cat $PAIRFILE 2> /dev/null | tr '\n' ';')" -v near=$HUNT_NEAR '
    BEGIN { np = split(pairs, p, ";"); }
    NF >= 5 {
      ag = $2; dg = $3; if(dg >= 2147483648) dg -= 4294967296;
      if(n++) { if(ag != last) flips++; } else { lo = hi = ag; }
      if(ag < lo) lo = ag; if(ag > hi) hi = ag;
      if(!(ag in seen)) { seen[ag] = 1; values++; }
      last = ag; line = $0;
      # at the edge of a known gap: the upper step of the lowest such pair
      for(i = 1; i <= np; i++) {
        if(split(p[i], ab, " ") != 2) continue;
        if((ag == ab[2] && dg <= near) || (ag == ab[1] && dg >= ab[2] - ab[1] - near && dg <= ab[2] - ab[1] + near))
          if(!edge || ab[2] < edge) { edge = ab[2]; edgelo = ab[1]; }
      }
    }
    END { if(n) printf("%d %d %d %d %d %d %d %s\n", flips, values, lo, hi, dg, edgelo, edge, line); }')
  [ -z "$res" ] && return
  set -- $res
  flips=$1; values=$2; lo=$3; hi=$4; dg=$5; edgelo=$6; edge=$7
  shift 7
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
    lower_cap $hi "hunting $lo <-> $hi, $flips flips in $HUNT_SAMPLES samples, twice (gain $GAIN)"
    grep -qx "$pair" $PAIRFILE 2> /dev/null || echo "$pair" >> $PAIRFILE
  elif [ $edge -gt 0 -a $((edge - 1)) -lt $agcap ] ; then
    lower_cap $edge "at the edge of the known gap $edgelo <-> $edge (gain $GAIN)"
  fi
}

# lower the again cap below the step $1, keeping the cap from before
lower_cap() {
  cap=$(($1 - 1))
  [ -f $CAPFILE ] && read orig x < $CAPFILE || orig=$agcap
  /scripts/cmd video again $cap > /dev/null && echo "$orig $cap" > $CAPFILE
  log "again cap $agcap -> $cap: $2"
}

loop() {
  last=
  CONT_SET=; CONT_MOVING=
  logged=0
  while true ; do
    GAIN=
    hunt
    if [ "$(/scripts/cmd video aezone)" = "ok" ] ; then
      # the weights file and a status line: threshold, number of sky zones
      awk -v pct=$SKY_PCT -v cpct=$SKY_CONT_PCT -v ratio=$SKY_RATIO -v margin=$SKY_MARGIN -v border=$SKY_BORDER -v w=$ITMP/sky_ae.w '
      {
        for(i = 1; i <= NF; i++) {
          x = n % 15; y = int(n / 15); n++; z[n] = $i;
          in_[n] = (x >= border && x < 15 - border && y >= border && y < 15 - border);
          if(in_[n]) s[++m] = $i;
        }
      }
      END {
        if(n != 225 || m < 1) exit 1;
        # sort a copy of the zones inside the border to find the percentile
        for(i = 2; i <= m; i++) for(j = i; j > 1 && s[j - 1] > s[j]; j--) { t = s[j]; s[j] = s[j - 1]; s[j - 1] = t; }
        k = int(m * pct / 100); if(k < 1) k = 1;
        thr = s[k] * ratio + margin;
        sky = 0; line = "";
        for(i = 1; i <= n; i++) {
          v = (in_[i] && z[i] <= thr) ? 8 : 0;
          if(v) sky++;
          # (busybox awk takes "line (...)" for a function call)
          if((i - 1) % 15) line = line " ";
          line = line v;
          if(i % 15 == 0) { print line > w; line = ""; }
        }
        close(w);
        c = int(m * cpct / 100); if(c < 1) c = 1;
        printf("%d %d %d %d %d\n", s[k], thr, sky, s[m], s[c]);
      }' $ITMP/aezone > $STATUS.tmp && {
        cur=$(cat $ITMP/sky_ae.w)
        if [ "$cur" != "$last" ] ; then
          /scripts/cmd video aeweight set /tmp/sky_ae.w > /dev/null && last="$cur"
        fi
        [ -z "$GAIN" ] && GAIN=$(/scripts/cmd video gain | head -1)
        read x x x x luma < $STATUS.tmp
        cont_control $luma
        line="sky_p${SKY_PCT},threshold,zones,max,p${SKY_CONT_PCT}=$(tr ' ' ',' < $STATUS.tmp) gain=$(echo $GAIN | tr ' ' ',') again_cap=$(number video again) cont=$CONT_NOW/$CONT_TARGET"
        echo "$(date +"%H:%M:%S") $line" > $STATUS
        now=$(cut -d. -f1 /proc/uptime)
        if [ $((now - logged)) -ge $LOG_EVERY ] ; then
          log "$line aecomp=$(number video aecomp)"
          logged=$now
        fi
        if [ -f $ZONEFLAG ] ; then
          set -- $(date +"%Y%m%d %H:%M:%S")
          echo "$2 $GAIN $(number video cont) $(number video bri) $(tr -s ' \n' '  ' < $ITMP/aezone)" >> ${ZONELOG}_$1.log
        fi
      }
    fi
    sleep $INTERVAL
  done
}

case "$1" in
  start)
    # already running: only resume the cont control if it was stopped by others
    [ -f $PIDFILE ] && kill -0 $(cat $PIDFILE) 2> /dev/null && { rm -f $CONTSTOP; exit 0; }
    rm -f $CONTSTOP
    # keep the weights to restore at stop
    [ -f $DEFAULT ] || { /scripts/cmd video aeweight > /dev/null && cp $ITMP/aeweight $DEFAULT; }
    log "start, settings:" $(ls $CONFS 2> /dev/null)
    loop < /dev/null > /dev/null 2>&1 &
    echo $! > $PIDFILE
  ;;
  stop)
    [ -f $PIDFILE ] && kill $(cat $PIDFILE) 2> /dev/null
    rm -f $PIDFILE $CONTSTOP
    release_cap "stop"
    release_cont "stop"
    log "stop"
    [ -f $DEFAULT ] && /scripts/cmd video aeweight set /tmp/${DEFAULT##*/} > /dev/null
  ;;
  status)
    [ -f $PIDFILE ] && kill -0 $(cat $PIDFILE) 2> /dev/null && echo running || echo stopped
    cat $STATUS 2> /dev/null
    [ -f $CAPFILE ] && echo "again cap lowered against hunting (before, ours): $(cat $CAPFILE)"
    [ -f $CONTFILE ] && echo "cont control (before, ours): $(cat $CONTFILE)"
    [ -f $PAIRFILE ] && echo "known hunting pairs: $(cat $PAIRFILE | tr '\n' ',')"
  ;;
  *)
    echo "Usage: $0 {start|stop|status}"
    exit 1
esac
