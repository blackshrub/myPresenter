// A MIDI device for controllers_test.dart on a Mac. It sends the MIDI messages that arrive on a UDP port of this
// computer, one message for each packet, and ends with the test.
import CoreMIDI
import Foundation

func fail(_ what: String) -> Never {
    FileHandle.standardError.write("pedal: \(what)\n".data(using: .utf8)!)
    exit(1)
}

var client = MIDIClientRef(), source = MIDIEndpointRef()
guard MIDIClientCreate("Test pedal" as CFString, nil, nil, &client) == noErr,
      MIDISourceCreate(client, "Test pedal" as CFString, &source) == noErr else { fail("no MIDI device") }

let port = UInt16(CommandLine.arguments[1])!
let socket = Foundation.socket(AF_INET, SOCK_DGRAM, 0)
var address = sockaddr_in()
address.sin_family = sa_family_t(AF_INET)
address.sin_port = port.bigEndian
address.sin_addr.s_addr = inet_addr("127.0.0.1")
let bound = withUnsafePointer(to: &address) {
    $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(socket, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) }
}
guard bound == 0 else { fail("port \(port) is in use") }

Thread { while readLine() != nil {}; exit(0) }.start()
print("ready")
fflush(stdout)

var message = [UInt8](repeating: 0, count: 16)
while true {
    let size = recv(socket, &message, message.count, 0)
    if size < 1 { continue }
    var packets = MIDIPacketList()
    withUnsafeMutablePointer(to: &packets) { list in
        _ = MIDIPacketListAdd(list, MemoryLayout<MIDIPacketList>.size, MIDIPacketListInit(list), 0, size, message)
        MIDIReceived(source, list)
    }
}
