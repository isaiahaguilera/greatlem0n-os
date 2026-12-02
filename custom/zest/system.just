# Turn passwordless sudo on or off for your user (asks for your password)
[group('System')]
toggle-sudo:
    sudo /usr/bin/toggle-passwordless-sudo
