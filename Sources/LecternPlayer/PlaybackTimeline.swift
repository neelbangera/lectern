import Foundation

/// The index of the last time at or before `time` in an ascending list, or nil if `time` comes before them all.
func lastIndex(atOrBefore time: Double, in times: [Double]) -> Int? {
    var low = 0
    var high = times.count
    while low < high {
        let middle = (low + high) / 2
        if times[middle] <= time {
            low = middle + 1
        } else {
            high = middle
        }
    }
    return low == 0 ? nil : low - 1
}

/// Half the seek bar's knob width. The knob's center marks the position, so it stops this far from each end; AppKit's regular slider knob is 24 points wide.
let seekBarKnobInset = 12.0

/// Where `time` sits across a seek bar `width` points wide whose range ends at `end` seconds, at the knob's center for that time. Nil for a time outside the range or an empty range.
func seekBarX(of time: Double, end: Double, width: Double) -> Double? {
    guard end > 0, time.isFinite, (0...end).contains(time) else { return nil }
    let track = max(width - 2 * seekBarKnobInset, 0)
    return seekBarKnobInset + track * time / end
}

/// Seconds as a clock, such as `4:05` or `1:02:09`. Negative and non-finite times show as `0:00`.
func clockText(_ seconds: Double) -> String {
    let total = seconds.isFinite ? max(0, Int(seconds)) : 0
    let (hours, minutes, rest) = (total / 3600, total / 60 % 60, total % 60)
    if hours > 0 {
        return String(format: "%d:%02d:%02d", hours, minutes, rest)
    }
    return String(format: "%d:%02d", minutes, rest)
}
