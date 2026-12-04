import Foundation

extension RytmKit {
    /// Imported iPad archives list unused places as entries for a track that does not exist.
    /// They would show up as "256" and fill all places, so they are dropped.
    public func withoutPlaceholderMacros() -> RytmKit {
        var kit = self
        for pad in kit.scenes.indices { kit.scenes[pad].entries.removeAll { !(0...12).contains($0.trackIndex) } }
        for pad in kit.performances.indices { kit.performances[pad].entries.removeAll { !(0...12).contains($0.trackIndex) } }
        return kit
    }
}
