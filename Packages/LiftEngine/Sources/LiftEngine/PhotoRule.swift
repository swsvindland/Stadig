/// How a progress photo is kept: small enough to sync, big enough to compare.
public enum PhotoRule {
    /// The most pixels on its long side.
    public static let longestSide = 1400
    /// The JPEG's quality, 0 to 1.
    public static let quality = 0.7

    /// A picture's size once it's stored, its shape kept. Never larger than it was, and never under a pixel.
    public static func storedSize(width: Int, height: Int) -> (width: Int, height: Int) {
        let longest = max(width, height)
        guard longest > longestSide else { return (max(1, width), max(1, height)) }
        let scale = Double(longestSide) / Double(longest)
        func scaled(_ side: Int) -> Int { max(1, Int((Double(side) * scale).rounded())) }
        return (scaled(width), scaled(height))
    }
}
