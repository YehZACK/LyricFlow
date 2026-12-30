import SwiftUI

extension MusicSource {
    var iconAssetName: String {
        switch self {
        case .appleMusic: return "ServiceAppleMusic"
        case .spotify: return "ServiceSpotify"
        case .shazam: return "ServiceShazam"
        }
    }

    // Recognition is an input source. The existing playback shortcut opens
    // the Music app for recognized tracks.
    var playbackApp: MusicSource {
        self == .spotify ? .spotify : .appleMusic
    }
}

struct ServiceBrandIcon: View {
    let source: MusicSource
    var size: CGFloat = 28

    var body: some View {
        Image(decorative: source.iconAssetName)
            .renderingMode(.original)
            .resizable()
            .scaledToFit()
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}
