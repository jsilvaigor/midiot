// The other end of MIDI out, for trying it without another music app.
//
//     swift Scripts/midi-monitor.swift            # opens the window
//     swift Scripts/midi-monitor.swift --check    # tests itself without a window, then quits
//
// In Midiot choose Settings › MIDI out › "Midiot Monitor". The window plays what arrives with
// the sounds built into macOS, and shows each channel, the keys still held and the latest messages.
// What happened is also printed, and kept in ~/Library/Logs/Midiot Monitor.log until the next run.
// "Send 5,000 notes" plays into Midiot from a virtual keyboard, to see that it survives a long run.
import AVFoundation
import CoreMIDI
import SwiftUI

enum Message: Equatable {
    case noteOn(Int, velocity: Int), noteOff(Int), controller(Int, value: Int), program(Int), other
}

/// Reads one MIDI 1.0 channel message out of a universal MIDI packet word.
func parse(_ word: UInt32) -> (channel: Int, message: Message)? {
    guard word >> 28 == 2 else { return nil }
    let channel = Int(word >> 16 & 0xF), a = Int(word >> 8 & 0x7F), b = Int(word & 0x7F)
    let message: Message = switch word >> 20 & 0xF {
    case 0x9 where b > 0: .noteOn(a, velocity: b)
    case 0x8, 0x9: .noteOff(a)
    case 0xB: .controller(a, value: b)
    case 0xC: .program(a)
    default: .other
    }
    return (channel, message)
}

func noteName(_ note: Int) -> String {
    ["C", "C♯", "D", "E♭", "E", "F", "F♯", "G", "A♭", "A", "B♭", "B"][note % 12] + "\(note / 12 - 1)"
}

/// Prints what matters for telling afterwards how a run went, and keeps it in a file.
/// Single notes are left to the window. Used from the main thread only.
final class RunLog {
    static let path = NSHomeDirectory() + "/Library/Logs/Midiot Monitor.log"
    private let file: FileHandle?
    private let clock = DateFormatter()

    init() {
        clock.dateFormat = "HH:mm:ss"
        FileManager.default.createFile(atPath: Self.path, contents: nil)
        file = FileHandle(forWritingAtPath: Self.path)
    }

    func write(_ text: String) {
        let line = Data("\(clock.string(from: Date()))  \(text)\n".utf8)
        try? FileHandle.standardOutput.write(contentsOf: line)
        try? file?.write(contentsOf: line)
    }
}

struct Channel {
    var program: Int?
    var isPedalDown = false
    var noteOns = 0
    /// Keys down now, and when each was pressed.
    var held: [Int: Date] = [:]
}

struct Line: Identifiable {
    let id: Int
    let text: String
}

final class Monitor: ObservableObject {
    static let runLength = 5000

    @Published var channels: [Int: Channel] = [:]
    @Published var lines: [Line] = []
    @Published var noteOns = 0
    @Published var sent = 0
    @Published var isSending = false
    @Published var problem: String?
    @Published var isMuted = false {
        didSet { engine.mainMixerNode.outputVolume = isMuted ? 0 : 1 }
    }

    private var client = MIDIClientRef()
    private(set) var port = MIDIEndpointRef()
    private var keyboard = MIDIEndpointRef()
    private var input = MIDIPortRef()
    private let engine = AVAudioEngine()
    private var synth: AVAudioUnitMIDIInstrument?
    private var messageCount = 0

    /// Nil during `--check`.
    private let log: RunLog?
    /// Notes since launch by channel; unlike `channels`, "Clear" leaves them.
    private var totals: [Int: Int] = [:]
    /// Held keys already reported as stuck.
    private var reported: Set<[Int]> = []

    init(playsSound: Bool, log: RunLog? = nil) {
        self.log = log
        if playsSound { startSound() }
        check(MIDIClientCreateWithBlock("Midiot Monitor" as CFString, &client) { [weak self] change in
            guard change.pointee.messageID == .msgSetupChanged else { return }
            DispatchQueue.main.async { self?.listenToMidiot() }
        })
        let receive: MIDIReceiveBlock = { [weak self] list, _ in
            let words = list.unsafeSequence().flatMap { Array($0.sequence()) }
            DispatchQueue.main.async { self?.receive(words) }
        }
        check(MIDIDestinationCreateWithProtocol(client, "Midiot Monitor" as CFString, ._1_0, &port, receive))
        // The same id every run, so Midiot finds the port again after a restart.
        check(MIDIObjectSetIntegerProperty(port, kMIDIPropertyUniqueID, 0x4D4D_4F4E))
        check(MIDISourceCreateWithProtocol(client, "Monitor Test Keyboard" as CFString, ._1_0, &keyboard))
        check(MIDIInputPortCreateWithProtocol(client, "In" as CFString, ._1_0, &input, receive))
        listenToMidiot()
        if log != nil { startLogging() }
    }

    private func startLogging() {
        log?.write(problem.map { "started with a problem: \($0)" } ?? "started, ports open")
        // By the last part only: the prefix depends on who signs the build.
        let isMidiot = { (app: NSRunningApplication?) in app?.bundleIdentifier?.hasSuffix(".Midiot") == true }
        let isRunning = NSWorkspace.shared.runningApplications.contains { isMidiot($0) }
        log?.write(isRunning ? "Midiot is running" : "Midiot is not running")
        for (name, text) in [
            (NSWorkspace.didLaunchApplicationNotification, "Midiot opened"),
            (NSWorkspace.didTerminateApplicationNotification, "Midiot QUIT or crashed"),
        ] {
            NSWorkspace.shared.notificationCenter.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
                guard isMidiot(note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication) else { return }
                self?.log?.write(text)
            }
        }
        // Otherwise the system may end the app without the summary being written.
        ProcessInfo.processInfo.disableSuddenTermination()
        Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in self?.reportStuckNotes() }
        NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: .main) { [weak self] _ in
            self?.writeSummary()
        }
    }

    private func reportStuckNotes() {
        for key in reported where channels[key[0]]?.held[key[1]] == nil {
            reported.remove(key)
            log?.write("ch \(key[0] + 1): \(noteName(key[1])) released")
        }
        for (number, channel) in channels {
            for (note, since) in channel.held where Date().timeIntervalSince(since) >= 5 {
                if reported.insert([number, note]).inserted {
                    log?.write("ch \(number + 1): \(noteName(note)) held for 5 s")
                }
            }
        }
    }

    private var heldNow: String {
        let held = channels.sorted { $0.key < $1.key }.flatMap { number, channel in
            channel.held.keys.sorted().map { "\(noteName($0)) on ch \(number + 1)" }
        }
        return held.isEmpty ? "none" : held.joined(separator: ", ")
    }

    private func writeSummary() {
        if isSending { log?.write("closed during the run, after \(sent) of \(Self.runLength) notes") }
        if totals.isEmpty {
            log?.write("closed: NOTHING was received. Is Midiot Monitor chosen in Settings › MIDI out?")
        } else {
            let counts = totals.sorted { $0.key < $1.key }.map { "ch \($0.key + 1): \($0.value)" }
            log?.write("closed: notes received \(counts.joined(separator: ", ")); still held: \(heldNow)")
        }
    }

    private func check(_ status: OSStatus) {
        guard status != noErr else { return }
        problem = status == kMIDIIDNotUnique ? "Another Midiot Monitor is open. Close one of them." : "MIDI error \(status)"
    }

    /// Midiot's "other apps" choice offers a port named Midiot instead of sending to ours.
    /// Connecting again to a port already connected changes nothing.
    private func listenToMidiot() {
        for index in 0..<MIDIGetNumberOfSources() {
            let source = MIDIGetSource(index)
            var name: Unmanaged<CFString>?
            MIDIObjectGetStringProperty(source, kMIDIPropertyName, &name)
            if name?.takeRetainedValue() as String? == "Midiot" { MIDIPortConnectSource(input, source, nil) }
        }
    }

    private func startSound() {
        let synth = AVAudioUnitMIDIInstrument(audioComponentDescription: AudioComponentDescription(
            componentType: kAudioUnitType_MusicDevice, componentSubType: kAudioUnitSubType_DLSSynth,
            componentManufacturer: kAudioUnitManufacturer_Apple, componentFlags: 0, componentFlagsMask: 0
        ))
        engine.attach(synth)
        engine.connect(synth, to: engine.mainMixerNode, format: nil)
        do {
            try engine.start()
            self.synth = synth
        } catch {
            problem = "No sound: \(error.localizedDescription)"
        }
    }

    func receive(_ words: [UInt32]) {
        for word in words {
            guard let (number, message) = parse(word) else { continue }
            synth?.sendMIDIEvent(UInt8(word >> 16 & 0xFF), data1: UInt8(word >> 8 & 0x7F), data2: UInt8(word & 0x7F))
            var channel = channels[number] ?? Channel()
            let text: String
            switch message {
            case let .noteOn(note, velocity):
                channel.held[note] = Date()
                channel.noteOns += 1
                noteOns += 1
                if totals[number] == nil { log?.write("ch \(number + 1): first note, \(noteName(note))") }
                totals[number, default: 0] += 1
                text = "on   \(noteName(note))  velocity \(velocity)"
            case let .noteOff(note):
                channel.held[note] = nil
                text = "off  \(noteName(note))"
            case let .controller(controller, value):
                if controller == 64 { channel.isPedalDown = value >= 64 }
                if controller == 120 || controller == 123 { channel.held = [:] }
                text = "controller \(controller) = \(value)"
            case let .program(program):
                if channel.program != program { log?.write("ch \(number + 1): program \(program)") }
                channel.program = program
                text = "program \(program)"
            case .other:
                text = String(format: "%08X", word)
            }
            channels[number] = channel
            messageCount += 1
            lines.append(Line(id: messageCount, text: "ch \(number + 1)  \(text)"))
        }
        if lines.count > 200 { lines.removeFirst(lines.count - 200) }
    }

    func clear() {
        channels = [:]
        lines = []
        noteOns = 0
        sent = 0
    }

    /// Plays single notes into Midiot, a hundred a second. Stopping early still releases the last.
    func sendRun() {
        clear()
        isSending = true
        log?.write("sending \(Self.runLength) notes to Midiot")
        var last: Int?
        Timer.scheduledTimer(withTimeInterval: 0.01, repeats: true) { [weak self] timer in
            guard let self else { return timer.invalidate() }
            if let note = last { self.play(0x2080_0000 | UInt32(note) << 8) }
            guard self.isSending, self.sent < Self.runLength else {
                self.isSending = false
                timer.invalidate()
                // Leaves the last notes time to come back.
                return DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
                    self.log?.write("run over: sent \(self.sent), received \(self.noteOns), still held: \(self.heldNow)")
                }
            }
            let note = 48 + self.sent * 7 % 36
            self.play(0x2090_0050 | UInt32(note) << 8)
            last = note
            self.sent += 1
        }
    }

    private func play(_ word: UInt32) {
        var list = MIDIEventList()
        let packet = MIDIEventListInit(&list, ._1_0)
        _ = MIDIEventListAdd(&list, MemoryLayout<MIDIEventList>.size, packet, 0, 1, [word])
        MIDIReceivedEventList(keyboard, &list)
    }
}

struct MonitorView: View {
    @ObservedObject var monitor: Monitor

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("\(monitor.noteOns) notes received").font(.title2.monospacedDigit())
                if monitor.sent > 0 {
                    Text("\(monitor.sent) sent").foregroundStyle(.secondary).monospacedDigit()
                }
                Spacer()
                Toggle("Mute", isOn: $monitor.isMuted)
                Button("Clear") { monitor.clear() }.disabled(monitor.isSending)
                Button(monitor.isSending ? "Stop" : "Send 5,000 notes") {
                    if monitor.isSending { monitor.isSending = false } else { monitor.sendRun() }
                }
            }
            if let problem = monitor.problem { Text(problem).foregroundStyle(.red) }
            if monitor.channels.isEmpty {
                Text("Waiting. In Midiot, choose Settings › MIDI out › Midiot Monitor, then play.")
                    .foregroundStyle(.secondary)
            }
            // Redrawn twice a second so the time a key has been held keeps counting.
            TimelineView(.periodic(from: .now, by: 0.5)) { context in
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(monitor.channels.keys.sorted(), id: \.self) { number in
                        row(number, monitor.channels[number]!, now: context.date)
                    }
                }
            }
            Divider()
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading) {
                        ForEach(monitor.lines) { Text($0.text).font(.body.monospaced()).id($0.id) }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .onChange(of: monitor.lines.last?.id) { _, id in proxy.scrollTo(id, anchor: .bottom) }
            }
        }
        .padding()
        .frame(minWidth: 620, minHeight: 420)
    }

    private func row(_ number: Int, _ channel: Channel, now: Date) -> some View {
        HStack {
            Text("Channel \(number + 1)").bold().frame(width: 90, alignment: .leading)
            Text(channel.program.map { "program \($0)" } ?? "no program").frame(width: 90, alignment: .leading)
            Text("\(channel.noteOns) notes").frame(width: 90, alignment: .leading)
            if channel.isPedalDown { Text("pedal").foregroundStyle(.blue) }
            ForEach(channel.held.keys.sorted(), id: \.self) { note in
                let seconds = Int(now.timeIntervalSince(channel.held[note]!))
                // Orange once it has been down long enough to be a stuck note.
                Text(seconds >= 5 ? "\(noteName(note)) \(seconds) s" : noteName(note))
                    .foregroundStyle(seconds >= 5 ? .orange : .primary)
            }
        }
        .monospacedDigit()
    }
}

struct MonitorApp: App {
    @StateObject private var monitor = Monitor(playsSound: true, log: RunLog())

    var body: some Scene {
        Window("Midiot Monitor", id: "monitor") {
            MonitorView(monitor: monitor).onAppear {
                // A script has no bundle, so it must ask to be a normal app with a window.
                NSApplication.shared.setActivationPolicy(.regular)
                NSApplication.shared.activate()
            }
        }
    }
}

/// Sends itself messages through the system's MIDI service and compares what arrives.
func selfCheck() -> Never {
    let monitor = Monitor(playsSound: false)
    var client = MIDIClientRef(), out = MIDIPortRef()
    MIDIClientCreateWithBlock("Midiot Monitor check" as CFString, &client, nil)
    MIDIOutputPortCreate(client, "Out" as CFString, &out)
    func send(_ words: [UInt32]) {
        for word in words {
            var list = MIDIEventList()
            let packet = MIDIEventListInit(&list, ._1_0)
            _ = MIDIEventListAdd(&list, MemoryLayout<MIDIEventList>.size, packet, 0, 1, [word])
            MIDISendEventList(out, monitor.port, &list)
        }
        RunLoop.main.run(until: Date().addingTimeInterval(0.3))
    }
    func expect(_ condition: Bool, _ what: String) {
        print(condition ? "ok    \(what)" : "FAIL  \(what)")
        if !condition { exit(1) }
    }
    expect(monitor.problem == nil, "ports open")
    send([0x20CD_3000, 0x209D_3C64, 0x209D_4064, 0x20BD_407F])
    expect(monitor.channels[13]?.program == 48, "program 48 on channel 14")
    expect(monitor.channels[13]?.held.keys.sorted() == [60, 64], "two keys held")
    expect(monitor.channels[13]?.isPedalDown == true, "pedal down")
    send([0x208D_3C00])
    expect(monitor.channels[13]?.held.keys.sorted() == [64], "a key left down is still shown")
    send([0x20BD_4000, 0x20BD_7B00])
    expect(monitor.channels[13]?.held.isEmpty == true && monitor.channels[13]?.isPedalDown == false, "all notes off")
    monitor.clear()
    send((0..<5000).flatMap { [0x2090_3C64 + UInt32($0 % 12) << 8, 0x2080_3C00 + UInt32($0 % 12) << 8] })
    RunLoop.main.run(until: Date().addingTimeInterval(1))
    expect(monitor.noteOns == 5000 && monitor.channels[0]?.held.isEmpty == true, "5,000 notes, none lost or stuck")
    exit(0)
}

if CommandLine.arguments.contains("--check") { selfCheck() }
// Control-C, closing the Terminal tab and `kill` all quit the usual way, so the summary is still written.
let interrupts = [SIGINT, SIGHUP, SIGTERM].map { number in
    signal(number, SIG_IGN)
    let source = DispatchSource.makeSignalSource(signal: number, queue: .main)
    source.setEventHandler { NSApplication.shared.terminate(nil) }
    source.resume()
    return source
}
MonitorApp.main()
