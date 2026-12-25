#!/bin/sh
# @description Installs or updates WebOS Chromium on the television from a package that lies on it, and reads the version back
# usage: sh -s <the package on the television> <the version the tree pins> (the script itself arrives on standard input)
# The package is an ipk that the tree pins by hash and that television-apply has copied here whole. The set's own
# service installs it the way the Homebrew Channel installs a package from a path; what the service answers is kept
# in a file, because luna-send prints only on a terminal. The truth is the version the installed app names afterwards.
ipk=$1
want=$2
id=io.github.sarahahzub.chromium
app=/media/developer/apps/usr/palm/applications/$id
log=/tmp/systemnix-install.log

have() {
    sed -n 's/.*"version": *"\([^"]*\)".*/\1/p' "$app/appinfo.json" 2>/dev/null | head -n 1
}

if [ "$(have)" = "$want" ]; then
    echo "already at $want"
    exit 0
fi
if [ ! -r "$ipk" ]; then
    echo "no package at $ipk"
    exit 1
fi
: > "$log"
/usr/bin/luna-send -n 1 luna://com.webos.appInstallService/dev/install "{\"id\":\"$id\",\"ipkUrl\":\"$ipk\"}" >> "$log" 2>&1
echo "luna-send ended with $?" >> "$log"
waited=0
wait_max=${SYSTEMNIX_INSTALL_WAIT:-90}
while [ "$waited" -lt "$wait_max" ]; do
    if [ "$(have)" = "$want" ]; then
        echo "installed $want after $waited s"
        exit 0
    fi
    sleep 2
    waited=$((waited + 2))
done
echo "still at $(have) after $waited s: $(tr '\n' ' ' < "$log" | cut -c1-300)"
exit 1
