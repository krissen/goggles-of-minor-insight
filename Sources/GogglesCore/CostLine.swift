import Vision

/// The line that says what a kingdom raid costs has a coin before the number, which Vision reads as a sign, not at all,
/// or as a digit: 650 orns then reads as 9 650, which the text cannot tell from a price. Where the digit stands can.
public enum CostLine {
    /// A lone digit before a group of three: "9 650".
    private static let lone = #"(?<!\d)\d(?= \d{3}(?: ?\d{3})* ?orns)"#

    /// Each read line with its box, a coin read as a digit written as "•".
    public static func texts(of results: [VNRecognizedTextObservation], size: CGSize) -> [(box: CGRect, text: String)] {
        let read = results.compactMap { result in result.topCandidates(1).first.map { (box: result.boundingBox, line: $0) } }
        func word(_ range: Range<String.Index>, of line: VNRecognizedText) -> CGRect? {
            (try? line.boundingBox(for: range))?.boundingBox
        }
        let labels = read.compactMap { result in result.line.string.range(of: "Costs:").flatMap { word($0, of: result.line) } }
        return read.map { box, line in
            var text = line.string
            if !labels.isEmpty, let digit = text.range(of: lone, options: .regularExpression), let place = word(digit, of: line),
               labels.contains(where: { isCoin(place, after: $0, size: size) }) {
                text.replaceSubrange(digit, with: "•")
            }
            return (box, text)
        }
    }

    /// Whether a lone digit's word stands where the coin does. In heights of "Costs:" from its right edge, the coin ends
    /// within 1.55 and a number's first digit ends after 1.65: after 1.8 when its box takes in a coin that was not read,
    /// and else it starts after 0.8, where the coin starts within 0.45. Measured with tools/measure_cost.swift. The boxes
    /// are Vision's, normalized to `size`.
    static func isCoin(_ digit: CGRect, after label: CGRect, size: CGSize) -> Bool {
        guard abs(digit.midY - label.midY) < label.height * 0.8, digit.minX > label.minX else { return false }
        let height = label.height * size.height
        return (digit.minX - label.maxX) * size.width / height < 0.6 && (digit.maxX - label.maxX) * size.width / height < 1.62
    }
}
