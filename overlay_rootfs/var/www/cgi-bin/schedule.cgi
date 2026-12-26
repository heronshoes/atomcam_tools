#!/bin/sh
#
# POST: the timeline and warnings of the settings sent by the page (JSON as hack_ini.cgi),
#       including the changes not saved yet (/scripts/schedule.sh list)

echo "Cache-Control: no-cache"
echo "Content-Type: text/plain"
echo ""

[ "$REQUEST_METHOD" = "POST" ] || exit 0
INI=/tmp/schedule_preview.$$
# the same parser as hack_ini.cgi, so that the preview shows what a save would write
awk '
function unescape(str,   out, c) {
  out = "";
  while((c = index(str, "\\")) > 0) {
    out = out substr(str, 1, c - 1);
    str = substr(str, c + 1);
    c = substr(str, 1, 1);
    if(c == "u") {
      str = substr(str, 6);
    } else {
      # a value is one line, so the control characters (\n, \t, ...) are dropped
      if(c !~ /[bfnrt]/) out = out c;
      str = substr(str, 2);
    }
  }
  return out str;
}
{
  json = json $0;
}
END {
  while(match(json, /"[A-Za-z0-9_]+"[ \t]*:[ \t]*/)) {
    key = substr(json, RSTART + 1);
    key = substr(key, 1, index(key, "\"") - 1);
    json = substr(json, RSTART + RLENGTH);
    if(substr(json, 1, 1) == "\"") {
      if(!match(json, /^"([^"\\]|\\.)*"/)) break;
      value = unescape(substr(json, 2, RLENGTH - 2));
    } else {
      match(json, /^[^,}]*/);
      value = substr(json, 1, RLENGTH);
    }
    json = substr(json, RLENGTH + 1);
    if(key ~ /^(appver|PRODUCT_MODEL|HOSTNAME|KERNELVER|ATOMHACKVER|HWADDR|HACK_INI_VERSION)/) continue;
    print key "=" value;
  }
}
' > $INI
HACK_INI=$INI /scripts/schedule.sh list
rm -f $INI
