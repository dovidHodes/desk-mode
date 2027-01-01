import Foundation

@main struct LimitTests {
    @MainActor static func main() async throws {
        var writes: [Int] = []
        let selection = ChargeLimit(50)
        selection.apply = { writes.append($0) }
        selection.track(true)
        selection.scrub(49)
        selection.scrub(80.7)
        precondition(selection.percent == 81 && writes.isEmpty)
        selection.track(false)
        precondition(writes == [81])
        selection.track(true)
        selection.scrub(59)
        selection.track(false)
        selection.confirm(81)
        precondition(writes == [81, 59])
        selection.cancelChange()
        precondition(selection.percent == 81)
        selection.track(true)
        selection.scrub(10)
        selection.track(false)
        precondition(writes.last == 20)
        selection.confirm(20)
        selection.scrub(75)
        selection.scrub(150)
        try await Task.sleep(for: .milliseconds(530))
        precondition(writes == [81, 59, 20, 100])
        selection.confirm(100)
        selection.commit()
        precondition(writes.count == 4)
        for number in 20...100 {
            let choice = ChargeMode.forSlider(number)
            precondition(choice.isValid && choice.limit == number)
            precondition(choice.behavior == (number == 100 ? .full : .drain))
        }
        print(
            "Slider: drag, release, queued changes, cancellation, keyboard, boundaries and full charge passed."
        )
    }
}
