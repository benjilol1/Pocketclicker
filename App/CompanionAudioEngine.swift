import Foundation
import AVFoundation

@MainActor
final class CompanionAudioEngine {
    static let shared = CompanionAudioEngine()

    var isMuted: Bool = false
    private var clickPlayer: AVAudioPlayer?
    private var voicePlayer: AVAudioPlayer?
    private var stopTask: Task<Void, Never>?

    private init() {
        configureSession()
    }

    func configureSession() {
        do {
            let session = AVAudioSession.sharedInstance()
            // .playback + .mixWithOthers ensures dog & cat sounds play clearly even if Silent Switch is on, without stopping Spotify/YouTube!
            try session.setCategory(.playback, options: [.mixWithOthers])
            try session.setActive(true)
        } catch {
            print("[CompanionAudioEngine] session error:", error)
        }
    }

    func play(charId: String, cue: String) {
        guard !isMuted else { return }

        let fileInfo: (filename: String, volume: Float, maxDuration: Double?, isVoice: Bool)?
        if charId == "chaz" {
            switch cue {
            case "click", "bark":
                fileInfo = ("sound.mp3", 0.85, nil, false)
            case "pant":
                fileInfo = ("lsnd_4a3e52982d.mp3", 0.90, 2.2, true)
            case "growl":
                fileInfo = ("lsnd_51daeba2ee.mp3", 0.92, 2.5, true)
            default:
                fileInfo = nil
            }
        } else if charId == "riley" {
            switch cue {
            case "click", "meow":
                fileInfo = ("sound.mp3", 0.78, nil, false)
            case "hiss":
                fileInfo = ("lsnd_fcce76a736.mp3", 0.88, nil, true)
            case "yawn":
                fileInfo = ("lsnd_43d8f00d90.mp3", 0.85, nil, true)
            case "purr":
                fileInfo = ("lsnd_9d377aa551.mp3", 0.90, nil, true)
            case "longPurr":
                fileInfo = ("lsnd_7974e93065.mp3", 0.88, 2.8, true)
            default:
                fileInfo = nil
            }
        } else {
            // Imported custom character fallback
            if cue == "click" {
                fileInfo = ("sound.mp3", 0.80, nil, false)
            } else {
                fileInfo = nil
            }
        }

        guard let info = fileInfo, let url = resolveAudioURL(charId: charId, filename: info.filename) else { return }

        do {
            let player = try AVAudioPlayer(contentsOf: url)
            player.volume = info.volume
            player.prepareToPlay()
            player.play()

            if info.isVoice {
                stopTask?.cancel()
                voicePlayer?.stop()
                voicePlayer = player
                if let maxDur = info.maxDuration {
                    stopTask = Task { [weak self, weak player] in
                        try? await Task.sleep(nanoseconds: UInt64(maxDur * 1_000_000_000))
                        guard !Task.isCancelled else { return }
                        if self?.voicePlayer === player {
                            player?.stop()
                        }
                    }
                }
            } else {
                clickPlayer = player
            }
        } catch {
            print("[CompanionAudioEngine] play error:", error)
        }
    }

    private func resolveAudioURL(charId: String, filename: String) -> URL? {
        let fm = FileManager.default
        let imported = CompanionStore.shared.importedCharactersURL
            .appendingPathComponent(charId, isDirectory: true)
            .appendingPathComponent(filename)
        if fm.fileExists(atPath: imported.path) { return imported }

        if let bundled = CompanionStore.shared.bundledCharactersURL?
            .appendingPathComponent(charId, isDirectory: true)
            .appendingPathComponent(filename),
           fm.fileExists(atPath: bundled.path) {
            return bundled
        }
        return nil
    }
}
