import Foundation
@main enum DeckAndSweepChecks {
    static func main() {
        precondition(DeckDirection.swipe(x: -53, y: 5, predicted: -130) == .next)
        precondition(DeckDirection.swipe(x: 30, y: -5, predicted: 132) == .previous)
        precondition(DeckDirection.swipe(x: 50, y: 98, predicted: 130) == nil)
        var nav = DeckNavigation()
        nav.request(.previous, now: 1)
        precondition(nav.change(from: "a", to: "b", now: 2) == .previous)
        precondition(nav.change(from: "b", to: "c", now: 3) == .next)
        precondition(nav.change(from: "c", to: "b", now: 4) == .previous)
        nav.request(.previous, now: 6)
        precondition(nav.change(from: "b", to: "z", now: 13) == .next)
        for dir in [DeckDirection.next, .previous] {
            let sign = Double(dir.rawValue)
            func frame(_ time: Double) -> DeckMotion { DeckMotion(elapsed:time,direction:dir) }
            precondition(frame(0).contact == 1 && frame(0.15).contact == 0 && frame(0.15).travel == 0)
            precondition(frame(0.30).travel * sign > 0 && frame(0.449).tuck > 0.99)
            precondition(!frame(0.45).outgoing && frame(0.569).travel == -sign)
            precondition(frame(0.7).travel * sign < 0 && frame(0.97).travel == 0)
            precondition(frame(1.22).contact == 1 && frame(1.22).tuck == 0)
            for i in 150...970 { precondition(frame(Double(i)/1000).contact == 0) }
        }
        var motor = DeckMotor()
        motor.set(true, at:0)
        precondition(motor.angle(at:0.25) == 3)
        motor.set(false, at:0.25)
        precondition(motor.angle(at:0.5) == 6 && motor.angle(at:30) == 6)
        motor.set(true, at:31)
        precondition(motor.angle(at:31) == 6 && motor.angle(at:32) > 6)
        print("PASS gestures, external/back/expired commands, five phases, tuck, stationary arm, spin-up, pause")
        let text = "Wi Wi\n汉字カナ"
        let pieces = ["Wi","Wi","汉字","カナ"]
        let words = pieces.enumerated().map { LyricWord(startTime:Double($0.offset), endTime:Double($0.offset+1),text:$0.element) }
        let line = LyricLine(startTime:0,endTime:4,text:text,words:words)
        let cues = WordSweep.cues(line:line,displayed:"Wi Wi\n漢字カナ")
        precondition(cues.map(\.range.location) == [0,3,6,8])
        precondition(cues[0].fragmentProgress(0.5,preceding:0,width:30,total:100) == 1)
        precondition(abs(cues[0].fragmentProgress(0.5,preceding:30,width:70,total:100) - 2.0/7) < 0.0001)
        precondition(cues[1].progress(0.7) == 0 && cues[1].progress(2) == 1)
        precondition(WordSweep.cues(line:line,displayed:"different").isEmpty)
        let long = WordSweep.Cue(range:NSRange(location:0,length:1),start:0,end:8)
        let fast = WordSweep.Cue(range:NSRange(location:1,length:1),start:8,end:8.03)
        precondition(long.progress(2) == 0.25 && abs(fast.progress(8.015)-0.5)<0.00001)
        print("PASS wrapped pixel widths, multilingual repeated ranges, line breaks, fallback, sustained and rapid tokens")
    }
}
