"""R5b: prints the iPhone's power telemetry as one line: accumulated system load, its sample count, the load now."""
import json
import subprocess
import time

raw = subprocess.run(
    ["pymobiledevice3", "diagnostics", "battery", "single", "--udid", "00008130-0018450C3661001C"],
    capture_output=True, text=True, check=True).stdout
data = json.loads(raw)
t = data["PowerTelemetryData"]
print(int(time.time()), t["AccumulatedSystemLoad"], t["SystemLoadAccumulatorCount"], t["SystemLoad"], data["UpdateTime"])
