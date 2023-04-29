netsh wlan stop hostednetwork
netsh wlan set hostednetwork mode=allow ssid=Phoenix key=boss8055
netsh wlan start hostednetwork
pause
netsh wlan show hostednetwork
pause
cmd