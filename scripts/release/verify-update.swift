import Foundation
import CryptoKit

// Verify with the public key shipped in the App, not just the signing key itself.
let arguments = CommandLine.arguments
guard arguments.count == 4,
      let keyData = Data(base64Encoded: arguments[1]),
      let signature = Data(base64Encoded: arguments[2]) else {
    fputs("Invalid update verification arguments\n", stderr)
    exit(1)
}
let key = try Curve25519.Signing.PublicKey(rawRepresentation: keyData)
let archive = try Data(contentsOf: URL(fileURLWithPath: arguments[3]), options: .mappedIfSafe)
guard key.isValidSignature(signature, for: archive) else {
    fputs("Update signature does not match the App public key\n", stderr)
    exit(1)
}
