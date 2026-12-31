import Foundation

@main struct MarqueeChecks {
    static func main() {
        let line = LyricLine(startTime: 10, endTime: 18, text: "一二三四五六七八九十甲乙丙丁戊", words: [
            LyricWord(startTime: 10, endTime: 11, text: "一二三四五"),
            LyricWord(startTime: 15, endTime: 16, text: "六七八九十"),
            LyricWord(startTime: 16, endTime: 18, text: "甲乙丙丁戊")
        ])
        let m = IslandMarquee(line, until: 18)
        precondition(m.pages.count == 2)
        precondition(m.page(at: 14.99)?.left == "一二三四五")
        precondition(m.page(at: 15)?.left == "六七八九十")
        precondition(m.page(at: 16)?.right == "甲乙丙丁戊")
        precondition(m.page(at: 11)?.left == "一二三四五")
        let single = LyricLine(startTime: 0, endTime: 3, text: "Hi")
        precondition(IslandMarquee(single, until: 3).pages.count == 1)
        let long = LyricLine(startTime: 0, endTime: 8, text: "short test words for a longer sentence")
        let pages = IslandMarquee(long, until: 8).pages
        precondition(pages.count > 1 && pages[0].right == pages[1].left)
        precondition(pages.last?.right == "sentence")
        print("PASS timed island, backward seek, short and untimed lines")
    }
}
