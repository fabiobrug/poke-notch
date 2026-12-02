// Checks that a file was signed with the private half of our public key, the same
// check every installed PokeNotch does before updating.
//
//   swift scripts/verify-update.swift <public key> <signature> <file>
import CryptoKit
import Foundation

let args = CommandLine.arguments
guard args.count == 4,
      let keyData = Data(base64Encoded: args[1].trimmingCharacters(in: .whitespacesAndNewlines)),
      let key = try? Curve25519.Signing.PublicKey(rawRepresentation: keyData),
      let signature = Data(base64Encoded: args[2].trimmingCharacters(in: .whitespacesAndNewlines)),
      let file = try? Data(contentsOf: URL(fileURLWithPath: args[3]), options: .mappedIfSafe) else {
    FileHandle.standardError.write(Data("verify-update: can't read the key, the signature or the file\n".utf8))
    exit(2)
}
guard key.isValidSignature(signature, for: file) else {
    FileHandle.standardError.write(Data("verify-update: the signature doesn't match scripts/update-public-key.txt\n".utf8))
    exit(1)
}
