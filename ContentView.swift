import SwiftUI
import AVFoundation

enum GameState {
    case title
    case game
    case result
}

struct ContentView: View {

    @State private var gameState: GameState = .title

    var body: some View {

        switch gameState {

        case .title:
            TitleView {
                gameState = .game
            }
            
        case .game:
            GameView {
                gameState = .title
            }

        case .result:
            Text("結果画面")
        }
    }
}

struct TitleView: View {

    let onStart: () -> Void

    var body: some View {

        VStack(spacing: 30) {

            Text("モグラ叩き")
                .font(.largeTitle)

            Button("開始") {
                onStart()
            }
            .buttonStyle(.borderedProminent)
        }
    }
}

struct GameView: View {

    let onGameFinished: () -> Void

    @State private var score = 0
    @State private var remainingTime = 60

    @State private var moleX: CGFloat = 100
    @State private var moleY: CGFloat = 100
    @State private var isMoleVisible = false

    @State private var audioEngine: AVAudioEngine?
    @State private var audioPlayerNode: AVAudioPlayerNode?
    @State private var audioFile: AVAudioFile?
    
    private let moleSize: CGFloat = 80

    var body: some View {

        VStack(spacing: 30) {

            Text("ゲーム中")
                .font(.largeTitle)

            Text("スコア: \(score)")
                .font(.title)

            Text("残り時間: \(remainingTime)秒")
                .font(.title)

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

                                score += 1

                                playHitSound()

                                withAnimation(.easeOut(duration: 0.15)) {
                                    isMoleVisible = false
                                }
                            }
                    }
                }
                .task {
                    await startMoleLoop(in: geometry.size)
                }
            }
            .background(Color.green.opacity(0.2))
        }
        .onAppear {
            remainingTime = 60
            isMoleVisible = false
            prepareHitSound()
        }
        .task {
            await startCountdown()
        }
    }

    private func startCountdown() async {
        while remainingTime > 0 {
            do {
                try await Task.sleep(for: .seconds(1))
            } catch {
                return
            }

            remainingTime -= 1
        }

        onGameFinished()
    }

    private func startMoleLoop(in size: CGSize) async {
        while !Task.isCancelled && remainingTime > 0 {
            do {
                let spawnDelay = Double.random(in: 1.0...2.0)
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
                let displayDuration = Double.random(in: 0.7...1.0)
                try await Task.sleep(for: .seconds(displayDuration))
            } catch {
                return
            }

            withAnimation(.easeOut(duration: 0.15)) {
                isMoleVisible = false
            }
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

            engine.attach(playerNode)
            engine.connect(
                playerNode,
                to: engine.mainMixerNode,
                format: file.processingFormat
            )

            try engine.start()

            audioFile = file
            audioEngine = engine
            audioPlayerNode = playerNode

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

