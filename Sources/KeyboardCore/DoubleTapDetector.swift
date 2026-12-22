/// Recognises two quick taps of a modifier key with nothing pressed in between.
public struct DoubleTapDetector: Sendable {
    private let maxHold: Double
    private let maxGap: Double
    private var pressedAt: Double?
    private var firstTapEndedAt: Double?

    public init(maxHold: Double = 0.25, maxGap: Double = 0.3) {
        self.maxHold = maxHold
        self.maxGap = maxGap
    }

    public mutating func keyDown(at time: Double) {
        if let ended = firstTapEndedAt, time - ended > maxGap { firstTapEndedAt = nil }
        pressedAt = time
    }

    /// Returns true when this release completes a double tap.
    public mutating func keyUp(at time: Double) -> Bool {
        guard let pressed = pressedAt, time - pressed <= maxHold else {
            reset()
            return false
        }
        pressedAt = nil
        if firstTapEndedAt != nil {
            firstTapEndedAt = nil
            return true
        }
        firstTapEndedAt = time
        return false
    }

    /// Call when any other key is pressed, so Option+1 never counts as a tap.
    public mutating func reset() {
        pressedAt = nil
        firstTapEndedAt = nil
    }
}
