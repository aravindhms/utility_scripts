import speedtest

print("Locating speedtest servers...")
s = speedtest.Speedtest()
s.get_servers()
best = s.get_best_server()
print(f"Closest/Best Server: {best['sponsor']} ({best['name']}) - {best['d']:.1f} km away | Latency: {best['latency']:.1f} ms")

print("Testing download speed...")
dl = s.download() / 1e6
print(f"Download: {dl:.2f} Mbps")

print("Testing upload speed...")
ul = s.upload() / 1e6
print(f"Upload: {ul:.2f} Mbps")
