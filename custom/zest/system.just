# System recipes for the zest command. build/02-system-config.sh builds
# every custom/zest/*.just file into /usr/bin/zest.

# Turn passwordless sudo on or off for your user (asks for your password)
[group('System')]
toggle-sudo:
    sudo /usr/bin/toggle-passwordless-sudo
