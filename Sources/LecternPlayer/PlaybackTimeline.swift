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

/// Seconds as a clock, such as `4:05` or `1:02:09`. Negative and non-finite times show as `0:00`.
func clockText(_ seconds: Double) -> String {
    let total = seconds.isFinite ? max(0, Int(seconds)) : 0
    let (hours, minutes, rest) = (total / 3600, total / 60 % 60, total % 60)
    if hours > 0 {
        return String(format: "%d:%02d:%02d", hours, minutes, rest)
    }
    return String(format: "%d:%02d", minutes, rest)
}
