import Foundation
import ShazamKit

/// Battery-friendly ShazamKit monitor: stops mic immediately after matching and auto-wakes 3s before track end.
@MainActor
public final class ShazamMonitor {
    public var onSnapshot: ((PlaybackSnapshot?) -> Void)?
    public var onStatusChange: ((String) -> Void)?

    private var session = SHManagedSession()
    private var monitorTask: Task<Void, Never>?

    public init() {}

    public func startSmartListening() {
        stop()
        monitorTask = Task { [weak self] in
            guard let self else { return }
            while !Task.isCancelled {
                self.onStatusChange?("正在透過 Shazam 辨識歌曲...")
                let result = await self.session.result()
                switch result {
                case .match(let match):
                    if let item = match.mediaItems.first {
                        let offset = item.predictedCurrentMatchOffset
                        let anchor = Date()
                        self.session.cancel()
                        let estimatedDuration = await LyricsFetcher.catalogDuration(item.appleMusicID) ?? 210
                        guard !Task.isCancelled else { return }
                        let snapshot = PlaybackSnapshot(
                            trackID: item.shazamID ?? UUID().uuidString,
                            title: item.title ?? "未知歌曲",
                            artist: item.artist ?? "",
                            duration: estimatedDuration,
                            currentPosition: offset,
                            isPlaying: true,
                            source: .shazam,
                            artworkURLString: item.artworkURL?.absoluteString,
                            referenceDate: anchor
                        )
                        self.onSnapshot?(snapshot)

                        let waitSeconds = max(15, estimatedDuration - offset - Date().timeIntervalSince(anchor) - 3.0)
                        self.onStatusChange?("已鎖定歌曲（省電休眠，歌曲結束前自動續辨識）")
                        try? await Task.sleep(nanoseconds: UInt64(waitSeconds * 1_000_000_000))
                    }
                case .noMatch:
                    self.onStatusChange?("未辨識到歌曲，8 秒後重試")
                    try? await Task.sleep(nanoseconds: 8_000_000_000)
                case .error(let err, _):
                    self.onStatusChange?("辨識錯誤：\(err.localizedDescription)")
                    try? await Task.sleep(nanoseconds: 10_000_000_000)
                }
            }
        }
    }

    public func stop() {
        monitorTask?.cancel()
        monitorTask = nil
        session.cancel()
        onStatusChange?("識歌模式已停止")
    }
}
