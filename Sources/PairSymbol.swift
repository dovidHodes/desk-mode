import AppKit

// Option B: center the pedestal on the full display, independent of the laptop.
func deskSymbol(width: CGFloat = 27) -> NSImage {
    let size = NSSize(width: width, height: round(width * 264 / 381))
    let image = NSImage(size: size, flipped: true) { frame in
        guard let context = NSGraphicsContext.current?.cgContext else { return false }
        context.saveGState()
        defer { context.restoreGState() }
        let scale = frame.width / 381
        context.translateBy(x: 0, y: (frame.height - 264 * scale) / 2)
        context.scaleBy(x: scale, y: scale)
        context.setStrokeColor(NSColor.black.cgColor)
        context.setLineWidth(width <= 27 ? 15.5 : 13)
        context.setLineCap(.round)
        context.setLineJoin(.round)

        let screen = CGRect(x: 23, y: 24, width: 242, height: 152)
        let mid = screen.midX
        for side in [mid - 24, mid + 24] {
            context.move(to: CGPoint(x: side, y: screen.maxY))
            context.addLine(to: CGPoint(x: side, y: 226))
        }
        context.move(to: CGPoint(x: mid - 31, y: 226))
        context.addLine(to: CGPoint(x: mid + 31, y: 226))
        context.strokePath()

        // End the back screen's outline at the two edges of the front screen.
        context.move(to: CGPoint(x: 215, y: screen.maxY))
        context.addLine(to: CGPoint(x: 42, y: screen.maxY))
        context.addArc(tangent1End: CGPoint(x: 23, y: 176), tangent2End: CGPoint(x: 23, y: 157), radius: 19)
        context.addArc(tangent1End: CGPoint(x: 23, y: 24), tangent2End: CGPoint(x: 42, y: 24), radius: 19)
        context.addArc(tangent1End: CGPoint(x: 265, y: 24), tangent2End: CGPoint(x: 265, y: 43), radius: 19)
        context.addLine(to: CGPoint(x: 265, y: 135))
        context.strokePath()

        context.move(to: CGPoint(x: 215, y: 222))
        context.addLine(to: CGPoint(x: 215, y: 148))
        context.addQuadCurve(to: CGPoint(x: 228, y: 135), control: CGPoint(x: 215, y: 135))
        context.addLine(to: CGPoint(x: 334, y: 135))
        context.addQuadCurve(to: CGPoint(x: 347, y: 148), control: CGPoint(x: 347, y: 135))
        context.addLine(to: CGPoint(x: 347, y: 222))
        context.strokePath()

        context.move(to: CGPoint(x: 200, y: 222))
        context.addLine(to: CGPoint(x: 362, y: 222))
        context.addLine(to: CGPoint(x: 362, y: 226))
        context.addCurve(
            to: CGPoint(x: 345, y: 243), control1: CGPoint(x: 362, y: 236),
            control2: CGPoint(x: 355, y: 243))
        context.addLine(to: CGPoint(x: 217, y: 243))
        context.addCurve(
            to: CGPoint(x: 200, y: 226), control1: CGPoint(x: 207, y: 243),
            control2: CGPoint(x: 200, y: 236))
        context.closePath()
        context.strokePath()
        return true
    }
    image.isTemplate = true
    image.accessibilityDescription = "Desk Mode"
    return image
}
