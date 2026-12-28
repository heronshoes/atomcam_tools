#!/bin/sh
#
# Keep logs on the SD card that survive a reboot, to find the cause of an unexpected one
# (the syslog is on the RAM disk and is lost):
#   /media/mmc/sdlog/status.log    every 256 seconds, one line of counters
#   /media/mmc/sdlog/messages.log  the lines added to the syslog /tmp/log/messages (every 10 seconds)
#   /media/mmc/sdlog/rtspserver.log, wpa_supplicant.log
#                                  the lines added to these logs in /tmp/log (every 10 seconds). They have no
#                                  time of their own: the time in front is that of the copy, up to about 10
#                                  seconds after the line was written
#   /media/mmc/sdlog/ntpd.log      the clock adjustments of ntpd (written by ntpd_event.sh)
# Each write is flushed to the card (fsync), so the lines up to a few seconds before a crash or a
# watchdog reset stay. logrotate keeps them small (/etc/logrotate.d/sdlog.conf).
#
# status.log fields (the counters since boot; compare two lines for a rate):
#   up         uptime in seconds
#   load       load average 1, 5, 15 minutes
#   cpu        user,system,idle,iowait,softirq in 1/100 s
#   free cached dirty swapfree   memory in kB
#   rx tx      bytes received / sent on wlan0
#   link level wireless link quality and signal level (dBm) of wlan0
#   mmc        sectors read, sectors written, I/O in progress on the SD card
#   icam       iCamera_app pid:VmRSS in kB ("-" when it is not running)
#
# usage: sdlog.sh start|stop

DIR=/media/mmc/sdlog
PIDFILE=/var/run/sdlog.pid
# the sizes of the logs in /tmp/log already copied, one file for each log (on the RAM disk like the logs)
POS=/tmp/sdlog_pos
# seconds between the status lines, and between the copies of the logs
STATUS_INTERVAL=256
MESSAGES_INTERVAL=10

# append <file>: append stdin to the file and write it out to the card
append() {
  cat >> $1
  # fsync through another descriptor of the same file writes out what was appended
  dd if=/dev/null of=$1 conv=notrunc,fsync 2> /dev/null
}

status() {
  pid=$(pidof iCamera_app)
  icam=-
  [ "$pid" != "" ] && icam="$pid:$(awk '/^VmRSS:/ { print $2 }' /proc/$pid/status 2> /dev/null)"
  awk -v date="$(date +"%Y/%m/%d %H:%M:%S")" -v icam="$icam" '
  FILENAME == "/proc/uptime" { up = int($1); }
  FILENAME == "/proc/loadavg" { load = $1 "," $2 "," $3; }
  FILENAME == "/proc/stat" && $1 == "cpu" { cpu = $2 "," $4 "," $5 "," $6 "," $8; }
  FILENAME == "/proc/meminfo" { mem[$1] = $2; }
  FILENAME == "/proc/net/dev" && /wlan0:/ { sub(/.*:/, ""); rx = $1; tx = $9; }
  FILENAME == "/proc/net/wireless" && /wlan0:/ { link = $3 + 0; level = $4 + 0; }
  FILENAME == "/proc/diskstats" && $3 == "mmcblk0" { mmc = $6 "," $10 "," $12; }
  END {
    printf("%s up=%d load=%s cpu=%s free=%d cached=%d dirty=%d swapfree=%d rx=%s tx=%s link=%s level=%s mmc=%s icam=%s\n",
      date, up, load, cpu, mem["MemFree:"], mem["Cached:"], mem["Dirty:"], mem["SwapFree:"],
      rx, tx, link, level, mmc, icam);
  }' /proc/uptime /proc/loadavg /proc/stat /proc/meminfo /proc/net/dev /proc/net/wireless /proc/diskstats
}

# put the time in front of each line
stamp() {
  awk -v date="$(date +"%Y/%m/%d %H:%M:%S")" '{ print date " : " $0; }'
}

# added <log> <filter>: copy what was added to /tmp/log/<log> since the last time (from the start after
# logrotate) through the filter
added() {
  [ -f /tmp/log/$1 ] || return
  size=$(wc -c < /tmp/log/$1)
  pos=$(cat ${POS}_$1 2> /dev/null)
  [ "$pos" = "" ] && pos=0
  [ $size -lt $pos ] && pos=0
  [ $size -eq $pos ] && return
  tail -c +$((pos + 1)) /tmp/log/$1 | head -c $((size - pos)) | $2 | append $DIR/${1%.log}.log
  echo $size > ${POS}_$1
}

loop() {
  echo "$(date +"%Y/%m/%d %H:%M:%S") boot up=$(cut -d. -f1 /proc/uptime)" | append $DIR/status.log
  echo "===== $(date +"%Y/%m/%d %H:%M:%S") boot" | append $DIR/messages.log
  next=0
  while true ; do
    up=$(cut -d. -f1 /proc/uptime)
    if [ $up -ge $next ] ; then
      status | append $DIR/status.log
      next=$((up + STATUS_INTERVAL))
    fi
    added messages cat
    added rtspserver.log stamp
    added wpa_supplicant.log stamp
    sleep $MESSAGES_INTERVAL
  done
}

case "$1" in
  start)
    [ -f $PIDFILE ] && kill -0 $(cat $PIDFILE) 2> /dev/null && exit 0
    mkdir -p $DIR
    loop < /dev/null > /dev/null 2>&1 &
    echo $! > $PIDFILE
  ;;
  stop)
    [ -f $PIDFILE ] && kill $(cat $PIDFILE) 2> /dev/null
    rm -f $PIDFILE
  ;;
  *)
    echo "Usage: $0 {start|stop}"
    exit 1
esac
