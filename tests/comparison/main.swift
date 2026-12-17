import Foundation

// Run from the repository root. These checks never launch or modify the app.
struct Film: Decodable {
  struct Chapter: Decodable {
    let text, stat: String
  }
  let asOf, id, provider: String
  let duration: Double
  let chapters: [Chapter]
}

let film = try JSONDecoder().decode(
  Film.self, from: Data(contentsOf: URL(fileURLWithPath: "ios/Reels/morning/episode.json")))
precondition(film.id == "morning" && film.provider == "Historical replay")
precondition(film.asOf == "2025-10-31" && (34...36).contains(film.duration))
precondition(film.chapters.map(\.stat) == OctoberComparison.stats)
let script = film.chapters.map(\.text).joined(separator: " ")
let headlines = OctoberComparison.headlines.map { $0.0 + " " + $0.1 }.joined(separator: " ")
for term in [
  "$441", "24 shares", "9.6%", "$513", "18%", "operating profit", "Tesla", "$198",
  "Meta", "$145", "$269", "$44,279",
] {
  precondition(script.contains(term) && headlines.contains(term), "Missing matched fact: \(term)")
}
precondition(script.contains("Nearly two thirds") && headlines.contains("66% of operating profit"))
let group = ComparisonGroup()
let empty = ComparisonGroup.Totals()
precondition(empty.accuracy == "—" && empty.perStart(0) == "—" && empty.mean(0) == "—")

func run(_ format: BriefFormat, consent: Bool, correct: Int) {
  var trial = ComparisonTrial()
  trial.begin(in: group, count: consent, now: 100, format: format)
  trial.begin(in: group, count: true, now: 101, format: .headlines)
  precondition(trial.counted == consent && trial.format == format && trial.stage == .brief)
  let keys = trial.questions.map(\.answer)
  precondition(keys.count == 3 && Set(keys) == ["$513", "Up $441", "66%"])
  trial.pause(105)
  trial.pause(110)
  trial.openQuestions(125)
  precondition(trial.paused && trial.stage == .brief)
  trial.resume(180)
  trial.resume(181)
  trial.openQuestions(210)
  trial.openQuestions(211)
  precondition(trial.briefSeconds == 35 && trial.stage == .questions)
  trial.pause(212)
  trial.submit(keys[0], in: group, now: 218)
  trial.resume(240)
  trial.submit("Missing answer", in: group, now: 241)
  precondition(trial.answers.isEmpty)
  for (i, question) in trial.questions.enumerated() {
    precondition(Set(question.choices).count == 4 && question.choices.contains(question.answer))
    let wrong = question.choices.first { $0 != question.answer }!
    trial.submit(i < correct ? question.answer : wrong, in: group, now: Double(242 + i))
  }
  trial.submit(keys[2], in: group, now: 300)
  precondition(trial.score == correct && trial.stage == .result && trial.seconds == 41)
}

for score in 0...3 {
  run(.video, consent: false, correct: score)
  run(.headlines, consent: false, correct: score)
}
precondition(group.totals.isEmpty, "Practice changed group totals")
var leftEarly = ComparisonTrial()
leftEarly.begin(in: group, count: true, now: 0, format: .video)
leftEarly.openQuestions(2)
leftEarly.submit(leftEarly.questions[0].answer, in: group, now: 3)
precondition(group.totals[.video]?.accuracy == "—", "An incomplete trial changed accuracy")
precondition(group.recallGap == nil, "A comparison needs both formats")
run(.video, consent: true, correct: 3)
run(.headlines, consent: true, correct: 1)
run(.headlines, consent: true, correct: 2)
let video = group.totals[.video]!
let text = group.totals[.headlines]!
precondition(video.starts == 2 && video.finishes == 1 && video.perStart(video.perfect) == "1/2")
precondition(video.accuracy == "100%" && video.briefSeconds == 35 && video.totalSeconds == 41)
precondition(text.starts == 2 && text.finishes == 2 && text.perStart(text.perfect) == "0/2")
precondition(text.accuracy == "50%" && text.mean(text.briefSeconds) == "35.0s")
precondition(text.mean(text.totalSeconds) == "41.0s")
precondition(group.recallGap == "+50.0 percentage points")
group.totals.removeAll()
precondition(group.totals.isEmpty)
print("Matched replay, consent, answer keys, pauses, early exits and group totals passed.")
