import Foundation

@main
enum RadioAndLockChecks {
    static func main() {
        let white = RadioRGB(0xffffff)
        var count = 0
        for r in stride(from: 0, through: 255, by: 5) {
            for g in stride(from: 0, through: 255, by: 5) {
                for b in stride(from: 0, through: 255, by: 5) {
                    let value = (r << 16) | (g << 8) | b
                    let p = RadioPalette(value)
                    precondition(p.shell.packed == value)
                    precondition(p.shell.contrast(with: p.legend) >= 4.5)
                    precondition(p.icon.contrast(with: p.keyTop) >= 4.5)
                    precondition(p.icon.contrast(with: p.keyBottom) >= 4.5)
                    precondition(p.display.contrast(with: white.mixed(with: p.display, fraction: 0.18)) >= 4.5)
                    count += 1
                }
            }
        }
        print("Radio contrast samples:", count)
    }
}
