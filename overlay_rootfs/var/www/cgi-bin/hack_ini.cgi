#!/bin/sh

# The page sends back the HACK_INI_VERSION it loaded. A save from a page loaded before
# hack.ini was changed (in another page, over SSH, on the SD-Card) is refused, so that
# it does not overwrite the change. A save without HACK_INI_VERSION is not checked.
version() {
  cat /media/mmc/hack.ini /tmp/hack.ini 2> /dev/null | md5sum | cut -d ' ' -f 1
}

if [ "$REQUEST_METHOD" = "POST" ]; then
  POST=/tmp/hack_ini_post.$$
  cat > $POST
  loaded=$(sed -n 's/.*"HACK_INI_VERSION" *: *"\([0-9a-f]*\)".*/\1/p' $POST)
  if [ "$loaded" != "" ] && [ "$loaded" != "$(version)" ]; then
    rm -f $POST
    echo "Status: 409 Conflict"
    echo "Cache-Control: no-cache"
    echo "Content-Type: text/plain"
    echo ""
    echo "hack.ini was changed after the page loaded it"
    exit 0
  fi
  echo "Cache-Control: no-cache"
  echo "Content-Type: text/plain"
  echo ""
  # a flat JSON object: {"KEY":"value","KEY":0,...} -> KEY=value lines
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
  ' $POST > /media/mmc/hack.ini
  rm -f $POST
  cat /media/mmc/hack.ini > /tmp/hack.ini
  # the page saves again with this one
  echo "HACK_INI_VERSION=`version`"
  exit 0
fi

echo "Cache-Control: no-cache"
echo "Content-Type: text/plain"
echo ""

awk '/^appver/ { print }' /atom/system/bin/app.ver
awk '/^PRODUCT_MODEL/ { print }' /atom/configs/.product_config
echo "HOSTNAME=`hostname`"
echo "KERNELVER=`uname -a`"
echo "ATOMHACKVER=`cat /etc/atomhack.ver`"
echo "HACK_INI_VERSION=`version`"
ifconfig | awk '/HWaddr/ { gsub(/^.*HWaddr */, ""); print "HWADDR=" $0}'
awk '
  /^appver/ { next; }
  /^PRODUCT_MODEL/ { next; }
  /^HOSTNAME/ { next; }
  /^KERNELVER/ { next; }
  /^ATOMHACKVER/ { next; }
  /^HWaddr/ { next; }
  { print; }
' /tmp/hack.ini
