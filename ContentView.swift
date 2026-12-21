import SwiftUI
import AVFoundation

enum GameState {
    case title
    case normalGame
    case bossGame
    case result
}

enum GamePhase {
    case normal
    case boss

    var duration: Int {
        switch self {
        case .normal:
            return GameParameters.normalGameDuration
        case .boss:
            return GameParameters.bossGameDuration
        }
    }

    var scorePerHit: Int {
        switch self {
        case .normal:
            return 1
        case .boss:
            return GameParameters.bossScorePerHit
        }
    }

    var spawnDelayRange: ClosedRange<Double> {
        switch self {
        case .normal:
            return GameParameters.normalSpawnDelayRange
        case .boss:
            let range = GameParameters.normalSpawnDelayRange
            let multiplier = GameParameters.bossMoleSpeedMultiplier
            return (range.lowerBound / multiplier)...(range.upperBound / multiplier)
        }
    }

    var displayDurationRange: ClosedRange<Double> {
        switch self {
        case .normal:
            return GameParameters.normalDisplayDurationRange
        case .boss:
            let range = GameParameters.normalDisplayDurationRange
            let multiplier = GameParameters.bossMoleSpeedMultiplier
            return (range.lowerBound / multiplier)...(range.upperBound / multiplier)
        }
    }

    var backgroundColor: Color {
        switch self {
        case .normal:
            return .white
        case .boss:
            return Color.pink.opacity(0.15)
        }
    }
}

enum BackgroundMusicTrack: String {
    case title = "Renkan_Title_trimmed"
    case game = "Renkan_Game_trimmed"
    case boss = "Renkan_Boss_trimmed"
    case result = "Renkan_Result"

    var loopSilenceDuration: TimeInterval {
        switch self {
        case .title:
            return GameParameters.titleBgmSilenceDuration
        case .game:
            return GameParameters.gameBgmSilenceDuration
        case .boss:
            return GameParameters.bossBgmSilenceDuration
        case .result:
            return GameParameters.resultBgmSilenceDuration
        }
    }
}

@MainActor
final class BackgroundMusicPlayer {

    private let audioEngine = AVAudioEngine()
    private let playerNode = AVAudioPlayerNode()
    private var audioBuffers: [BackgroundMusicTrack: AVAudioPCMBuffer] = [:]
    private var currentTrack: BackgroundMusicTrack?

    init() {
        audioEngine.mainMixerNode.outputVolume = GameParameters.bgmVolume
        audioEngine.attach(playerNode)
        audioEngine.connect(
            playerNode,
            to: audioEngine.mainMixerNode,
            format: nil
        )
    }

    func play(_ track: BackgroundMusicTrack) {
        if currentTrack == track && playerNode.isPlaying {
            return
        }

        guard let buffer = loadBuffer(for: track) else {
            return
        }

        let playbackBuffer: AVAudioPCMBuffer
        if track != .result {
            guard let loopBuffer = makeLoopBuffer(
                from: buffer,
                silenceDuration: track.loopSilenceDuration
            ) else {
                return
            }
            playbackBuffer = loopBuffer
        } else {
            playbackBuffer = buffer
        }

        stop()
        currentTrack = track

        do {
            if !audioEngine.isRunning {
                try audioEngine.start()
            }
        } catch {
            print("BGMの準備に失敗: \(error)")
            return
        }

        let options: AVAudioPlayerNodeBufferOptions = track == .result ? [] : [.loops]

        playerNode.scheduleBuffer(
            playbackBuffer,
            at: nil,
            options: options
        ) { [weak self] in
            guard track == .result else {
                return
            }

            Task { @MainActor in
                guard let self, self.currentTrack == .result else {
                    return
                }

                self.play(.title)
            }
        }

        playerNode.play()
    }

    func stop() {
        playerNode.stop()
        currentTrack = nil
    }

    private func makeLoopBuffer(
        from sourceBuffer: AVAudioPCMBuffer,
        silenceDuration: TimeInterval
    ) -> AVAudioPCMBuffer? {
        let sampleRate = sourceBuffer.format.sampleRate
        let gapFrameCount = AVAudioFrameCount(
            (silenceDuration * sampleRate).rounded()
        )
        let totalFrameCount = sourceBuffer.frameLength + gapFrameCount

        guard let loopBuffer = AVAudioPCMBuffer(
            pcmFormat: sourceBuffer.format,
            frameCapacity: totalFrameCount
        ) else {
            return nil
        }

        loopBuffer.frameLength = totalFrameCount

        let sourceList = UnsafeMutableAudioBufferListPointer(
            sourceBuffer.mutableAudioBufferList
        )
        let loopList = UnsafeMutableAudioBufferListPointer(
            loopBuffer.mutableAudioBufferList
        )

        for index in 0..<min(sourceList.count, loopList.count) {
            guard let sourceData = sourceList[index].mData,
                  let loopData = loopList[index].mData else {
                continue
            }

            let sourceByteCount = Int(sourceList[index].mDataByteSize)
            let loopByteCount = Int(loopList[index].mDataByteSize)

            loopData.copyMemory(
                from: sourceData,
                byteCount: sourceByteCount
            )

            if loopByteCount > sourceByteCount {
                loopData
                    .advanced(by: sourceByteCount)
                    .initializeMemory(
                        as: UInt8.self,
                        repeating: 0,
                        count: loopByteCount - sourceByteCount
                    )
            }
        }

        return loopBuffer
    }

    private func loadBuffer(for track: BackgroundMusicTrack) -> AVAudioPCMBuffer? {
        if let audioBuffer = audioBuffers[track] {
            return audioBuffer
        }

        guard let asset = NSDataAsset(name: track.rawValue) else {
            print("BGMアセットが見つかりません: \(track.rawValue)")
            return nil
        }

        do {
            let fileURL = FileManager.default.temporaryDirectory
                .appendingPathComponent("\(track.rawValue).wav")

            try asset.data.write(to: fileURL)

            let file = try AVAudioFile(forReading: fileURL)
            let frameCapacity = AVAudioFrameCount(file.length)

            guard let buffer = AVAudioPCMBuffer(
                pcmFormat: file.processingFormat,
                frameCapacity: frameCapacity
            ) else {
                print("BGMバッファを作成できません: \(track.rawValue)")
                return nil
            }

            try file.read(into: buffer)
            audioBuffers[track] = buffer
            return buffer

        } catch {
            print("BGMの読み込みに失敗: \(error)")
            return nil
        }
    }
}

struct ContentView: View {

    @State private var gameState: GameState = .title
    @State private var finalScore = 0
    @State private var highScore = 0
    @State private var backgroundMusic = BackgroundMusicPlayer()

    var body: some View {

        switch gameState {

        case .title:
            TitleView(highScore: highScore) {
                backgroundMusic.play(.title)
                gameState = .normalGame
            }
            .onAppear {
                backgroundMusic.play(.title)
            }
            
        case .normalGame:
            GameView(
                highScore: highScore,
                phase: .normal,
                initialScore: 0,
                onGameStarted: {
                    backgroundMusic.play(.game)
                }
            ) { score in
                finalScore = score
                gameState = .bossGame
            }

        case .bossGame:
            GameView(
                highScore: highScore,
                phase: .boss,
                initialScore: finalScore,
                onGameStarted: {
                    backgroundMusic.play(.boss)
                }
            ) { score in
                finalScore = score
                backgroundMusic.stop()
                backgroundMusic.play(.result)
                gameState = .result
            }

        case .result:
            ResultView(score: finalScore, highScore: highScore) {
                highScore = max(highScore, finalScore)
                backgroundMusic.play(.title)
                gameState = .title
            }
            .onAppear {
                backgroundMusic.play(.result)
            }
        }
    }
}

struct TitleView: View {

    let highScore: Int
    let onStart: () -> Void

    var body: some View {

        VStack(spacing: 30) {

            Text("モグラ叩き")
                .font(.largeTitle)

            Text("ハイスコア: \(highScore)")
                .font(.title)
                .foregroundStyle(.blue)

            Text("タップ")
                .font(.title)
                .foregroundStyle(.red)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
        .onTapGesture {
            onStart()
        }
    }
}

struct ResultView: View {

    let score: Int
    let highScore: Int
    let onReturnToTitle: () -> Void

    var body: some View {
        VStack(spacing: 30) {
            Text("ハイスコア: \(highScore)")
                .font(.title)
                .foregroundStyle(.blue)

            Text("スコア: \(score)")
                .font(.system(size: 48, weight: .bold))

            Text("タップ")
                .font(.title)
                .foregroundStyle(.red)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
        .onTapGesture {
            onReturnToTitle()
        }
    }
}

struct GameView: View {

    let highScore: Int
    let phase: GamePhase
    let initialScore: Int
    let onGameStarted: () -> Void
    let onGameFinished: (Int) -> Void

    @State private var score = 0
    @State private var remainingTime = GameParameters.normalGameDuration

    @State private var moleX: CGFloat = 100
    @State private var moleY: CGFloat = 100
    @State private var isMoleVisible = false

    @State private var audioEngine: AVAudioEngine?
    @State private var audioPlayerNode: AVAudioPlayerNode?
    @State private var audioGainUnit: AVAudioUnitEQ?
    @State private var audioFile: AVAudioFile?
    
    private let moleSize: CGFloat = 80

    var body: some View {

        VStack(spacing: 30) {

            VStack(spacing: 8) {
                Text("ハイスコア: \(highScore)")
                    .font(.title)
                    .foregroundStyle(.blue)

                Text("スコア: \(score)")
                    .font(.title)
            }

            VStack(spacing: 8) {
                Text("残り時間: \(remainingTime)秒")
                    .font(.title)

                Text("モグラをタップ！")
                    .font(.title)
                    .foregroundStyle(.red)
            }

            GeometryReader { geometry in

                ZStack {
                    if isMoleVisible {
                        Circle()
                            .fill(Color.red)
                            .frame(
                                width: moleSize,
                                height: moleSize
                            )
                            .position(
                                x: moleX,
                                y: moleY
                            )
                            .transition(.scale.combined(with: .opacity))
                            .onTapGesture {

                                score += phase.scorePerHit

                                playHitSound()

                                hideMoleImmediately()
                            }
                    }
                }
                .task {
                    await startMoleLoop(in: geometry.size)
                }
            }
            .background(Color.green.opacity(0.2))
        }
        .background(phase.backgroundColor.ignoresSafeArea())
        .onAppear {
            score = initialScore
            remainingTime = phase.duration
            isMoleVisible = false
            prepareHitSound()
        }
        .task {
            await startCountdown()
        }
    }

    private func startCountdown() async {
        onGameStarted()

        while remainingTime > 0 {
            do {
                try await Task.sleep(for: .seconds(1))
            } catch {
                return
            }

            remainingTime -= 1
        }

        onGameFinished(score)
    }

    private func startMoleLoop(in size: CGSize) async {
        while !Task.isCancelled && remainingTime > 0 {
            do {
                let spawnDelay = Double.random(in: phase.spawnDelayRange)
                try await Task.sleep(for: .seconds(spawnDelay))
            } catch {
                return
            }

            guard remainingTime > 0 else {
                return
            }

            moveMole(in: size)

            withAnimation(.easeIn(duration: 0.15)) {
                isMoleVisible = true
            }

            do {
                let displayDuration = Double.random(in: phase.displayDurationRange)
                try await Task.sleep(for: .seconds(displayDuration))
            } catch {
                return
            }

            withAnimation(.easeOut(duration: 0.15)) {
                isMoleVisible = false
            }
        }
    }

    private func hideMoleImmediately() {
        var transaction = Transaction()
        transaction.animation = nil

        withTransaction(transaction) {
            isMoleVisible = false
        }
    }

    private func moveMole(in size: CGSize) {

        let radius = moleSize / 2

        let maxX = max(radius, size.width - radius)
        let maxY = max(radius, size.height - radius)

        moleX = CGFloat.random(in: radius...maxX)
        moleY = CGFloat.random(in: radius...maxY)
    }
    
    private func prepareHitSound() {

        guard let asset = NSDataAsset(name: "e_hit") else {
            print("効果音アセットが見つかりません")
            return
        }

        do {
            let fileURL = FileManager.default.temporaryDirectory
                .appendingPathComponent("e_hit.wav")

            try asset.data.write(to: fileURL)

            let file = try AVAudioFile(forReading: fileURL)
            let engine = AVAudioEngine()
            let playerNode = AVAudioPlayerNode()
            let gainUnit = AVAudioUnitEQ(numberOfBands: 1)
            gainUnit.globalGain = GameParameters.effectSoundGain

            engine.attach(playerNode)
            engine.attach(gainUnit)
            engine.connect(
                playerNode,
                to: gainUnit,
                format: file.processingFormat
            )
            engine.connect(
                gainUnit,
                to: engine.mainMixerNode,
                format: file.processingFormat
            )

            try engine.start()

            audioFile = file
            audioEngine = engine
            audioPlayerNode = playerNode
            audioGainUnit = gainUnit

            print("効果音の準備完了")

        } catch {
            print("効果音の準備に失敗: \(error)")
        }
    }

    private func playHitSound() {

        guard let audioPlayerNode, let audioFile else {
            print("音声プレイヤーが初期化されていません")
            return
        }

        audioPlayerNode.stop()
        audioPlayerNode.scheduleFile(
            audioFile,
            at: nil,
            completionHandler: nil
        )
        audioPlayerNode.play()
    }
}

