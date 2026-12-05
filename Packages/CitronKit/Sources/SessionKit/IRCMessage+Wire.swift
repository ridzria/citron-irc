import Foundation
import IRCKit

extension IRCMessage {
    /// The message as bytes to write to the socket, ending in CR LF.
    ///
    /// CR, LF and NUL are removed first, so text typed by the user (or pasted)
    /// can never smuggle in a second command.
    public var wireData: Data {
        var scalars = String.UnicodeScalarView()
        for scalar in serialized.unicodeScalars where scalar != "\r" && scalar != "\n" && scalar != "\0" {
            scalars.append(scalar)
        }
        var data = Data(String(scalars).utf8)
        data.append(contentsOf: [0x0D, 0x0A])
        return data
    }
}
