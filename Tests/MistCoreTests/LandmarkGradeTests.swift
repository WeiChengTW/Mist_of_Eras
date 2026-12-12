import Testing
@testable import MistCore

@Suite("LandmarkGrade & set medals")
struct LandmarkGradeTests {
    @Test func categoryVariantsMapToOneGrade() {
        #expect(LandmarkGrade(category: "UNESCO 世界遺產") == .worldHeritage)
        #expect(LandmarkGrade(category: "國定古蹟") == .national)
        #expect(LandmarkGrade(category: "國定考古遺址") == .national)
        for municipal in ["直轄市定古蹟", "縣(市)定古蹟", "縣定古蹟", "市定古蹟"] {
            #expect(LandmarkGrade(category: municipal) == .municipal)
        }
        #expect(LandmarkGrade(category: "歷史建築") == .registered)
        #expect(LandmarkGrade(category: nil) == .registered)
    }

    @Test func everyBuiltInWorldHeritageIsGraded() {
        let world = LandmarkCatalog.all.filter { $0.id.hasPrefix("whc-") }
        #expect(world.count > 1_000)
        #expect(world.allSatisfy { $0.grade == .worldHeritage })
    }

    @Test func targetMedalsAreReachableAndCapped() {
        let landmarks = LandmarkCatalog.all
        var progress = ExplorerProgress()
        let mingQing = landmarks.filter { $0.era == .mingQing }.prefix(30)
        for lm in mingQing { progress.unlockedLandmarks[lm.id] = .init(landmarkID: lm.id, unlockedCoordinate: lm.coordinate) }
        let master = MedalCatalog.medal(id: "medal-ming-qing-master")!
        #expect(AchievementEvaluator.isSatisfied(master, progress: progress, landmarks: landmarks))

        // 目標 30 座但只有 2 座符合時，以 2 座為準
        let counts = AchievementEvaluator.landmarkCounts(
            era: nil, grade: .national, region: nil, target: 30,
            progress: progress, landmarks: Array(landmarks.filter { $0.grade == .national }.prefix(2))
        )
        #expect(counts.required == 2)
    }
}
