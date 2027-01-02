import SwiftUI

/// Bleed past the label before masking so rotating subpixel edges cannot
/// expose a horizontal seam. The sleeve uses the same crop without a circle.
struct VinylLabelImage: View {
    let image: UIImage

    var body: some View {
        GeometryReader { proxy in
            let diameter = min(proxy.size.width, proxy.size.height)
            Image(uiImage: image)
                .resizable()
                .interpolation(.high)
                .scaledToFill()
                .scaleEffect(1.04)
                .frame(width: diameter, height: diameter)
                .clipped()
                .clipShape(Circle())
                .position(x: proxy.size.width * 0.5, y: proxy.size.height * 0.5)
        }
        .accessibilityHidden(true)
    }
}
