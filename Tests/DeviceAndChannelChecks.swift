import Foundation
@main struct DeviceAndChannelChecks {
    static func main() throws {
        var meter = DeviceDownloadRate()
        precondition(meter.sample(["en0":100, "pdp_ip0":50], at: 0) == nil)
        precondition(meter.sample(["en0":1_000_100, "pdp_ip0":500_050], at: 1.5) == 1)
        precondition(meter.sample(["en0":100], at: 2.5) == nil)
        precondition(meter.sample(["en0":100], at: 3.5) == 0)
        precondition(meter.sample(["en0":3], at: 4.5) == nil)
        precondition(meter.sample(["en0":UInt32.max-99], at: 14) == nil)
        precondition(meter.sample(["en0":100], at: 15) == 0.0002)
        precondition(meter.sample([:], at: 16) == nil)
        print("PASS device aggregation, reset, switch, counter wrap, missing interfaces")
        func claim(_ value: String) -> [String:Any] {
            ["mainsnak":["datavalue":["value":value]]]
        }
        let claims = ["P1902":[claim("abcdefghijklmnopqrstuv")], "P2397":[claim("UCabcdefghijklmnopqrstuv")], "P2850":[claim("10")]]
        let data = try JSONSerialization.data(withJSONObject:["entities":["Q1":["claims":claims]]])
        let links = ArtistChannels(data: data, item: "Q1", appleURL: URL(string:"https://music.apple.com/artist/a/10"))
        precondition(links?.spotify?.host == "open.spotify.com" && links?.youtube?.host == "www.youtube.com")
        precondition(ArtistChannels(data:data,item:"Q1",appleURL:URL(string:"https://music.apple.com/artist/b/11")) == nil)
        precondition(ArtistChannels.request("Q1&ids=Q2") == nil)
        print("PASS channel IDs and conflicting Apple IDs")
    }
}
