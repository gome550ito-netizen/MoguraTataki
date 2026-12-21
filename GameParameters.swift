import Foundation

enum GameParameters {
    static let titleBgmSilenceDuration: TimeInterval = 0.109
    static let gameBgmSilenceDuration: TimeInterval = 0.023
    static let bossBgmSilenceDuration: TimeInterval = 0.021
    static let resultBgmSilenceDuration: TimeInterval = 0.0

    static let normalGameDuration = 40
    static let bossGameDuration = 20
    static let gameDuration = normalGameDuration + bossGameDuration

    static let bossMoleSpeedMultiplier = 1.8
    static let bossScorePerHit = 2

    static let normalSpawnDelayRange = 1.0...2.0
    static let normalDisplayDurationRange = 0.7...1.0

    static let bgmVolume: Float = 0.4
    static let effectSoundGain: Float = 6.0
}
