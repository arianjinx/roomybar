// Launches RoomyBar fresh and measures it: launch to its first run loop pass, physical footprint, and idle CPU.
// With an original app's executable it measures that one the same way beside it, runs alternating so background
// load hits both alike. The original has no ready signal, so only its footprint and idle CPU are read.
// Usage: bench <runs> <idle seconds> <roomybar executable> [original executable]
import Darwin
import Foundation

let runs = Int(CommandLine.arguments[1]) ?? 5
let idle = Double(CommandLine.arguments[2]) ?? 20
let roomybar = CommandLine.arguments[3]
let original = CommandLine.arguments.count > 4 ? CommandLine.arguments[4] : nil
let readyFile = NSTemporaryDirectory() + "roomybar-ready-\(getpid())"
let quiet = ["-loginItemConfigured", "YES", "-readyFile", readyFile]

func now() -> Double { Double(clock_gettime_nsec_np(CLOCK_UPTIME_RAW)) / 1e6 }

func usage(_ pid: pid_t) -> rusage_info_v4 {
  var info = rusage_info_v4()
  withUnsafeMutablePointer(to: &info) {
    $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { _ = proc_pid_rusage(pid, RUSAGE_INFO_V4, $0) }
  }
  return info
}

func cpuMs(_ u: rusage_info_v4) -> Double {
  var tb = mach_timebase_info()
  mach_timebase_info(&tb)
  return Double(u.ri_user_time + u.ri_system_time) * Double(tb.numer) / Double(tb.denom) / 1e6
}

func launch(_ exe: String) throws -> Process {
  let p = Process()
  p.executableURL = URL(fileURLWithPath: exe)
  p.arguments = quiet
  p.standardError = FileHandle.nullDevice
  try p.run()
  return p
}

func stop(_ p: Process) {
  p.terminate()
  p.waitUntilExit()
}

struct Samples {
  var launchMs: [Double] = []
  var footprint: [Double] = []
  var idleCpu: [Double] = []
}

func measureIdle(_ p: Process, into samples: inout Samples) {
  sleep(3)
  let a = usage(p.processIdentifier)
  usleep(useconds_t(idle * 1e6))
  let b = usage(p.processIdentifier)
  samples.footprint.append(Double(b.ri_phys_footprint) / 1_048_576)
  samples.idleCpu.append(cpuMs(b) - cpuMs(a))
}

func median(_ xs: [Double]) -> Double {
  let s = xs.sorted()
  return s.isEmpty ? 0 : s[s.count / 2]
}

func all(_ xs: [Double]) -> String { xs.map { String(format: "%.0f", $0) }.joined(separator: " ") }

var mine = Samples()
var theirs = Samples()
do {
  for _ in 0..<runs {
    try? FileManager.default.removeItem(atPath: readyFile)
    let t0 = now()
    let p = try launch(roomybar)
    while !FileManager.default.fileExists(atPath: readyFile) && now() - t0 < 5000 { usleep(500) }
    mine.launchMs.append(now() - t0)
    measureIdle(p, into: &mine)
    stop(p)
    usleep(300_000)
    if let original {
      let o = try launch(original)
      measureIdle(o, into: &theirs)
      stop(o)
      usleep(300_000)
    }
  }
} catch {
  FileHandle.standardError.write(Data("bench: \(error)\n".utf8))
  exit(1)
}
try? FileManager.default.removeItem(atPath: readyFile)

func report(_ name: String, _ s: Samples, launch: Bool) {
  print(name)
  var line = String(
    format: "  footprint_mb=%.1f idle_cpu_ms_per_s=%.3f runs=%d", median(s.footprint), median(s.idleCpu) / idle, runs)
  if launch { line = String(format: "  launch_ms=%.1f", median(s.launchMs)) + line }
  print(line)
  if launch { print("  all runs: launch_ms [\(all(s.launchMs))]") }
}

report("RoomyBar", mine, launch: true)
if let original { report("Original", theirs, launch: false) }
