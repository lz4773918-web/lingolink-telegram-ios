import CryptoKit
import Foundation

/// Wire format shared with the LingoLink desktop registration client.
struct LingoLinkRegistration: Decodable {
    let required: Bool
    let challenge: String?
    let difficulty: Int?
    let expires_at: Int64?

    enum VerificationError: LocalizedError {
        case invalid, expired

        var errorDescription: String? {
            switch self {
            case .invalid: return "注册验证参数无效，请重新提交。"
            case .expired: return "注册验证已超时，请重新提交。"
            }
        }
    }

    func fields() throws -> [String: String] {
        guard self.required else { return [:] }
        guard let challenge, challenge.utf8.count == 32, let difficulty,
              (1 ... 22).contains(difficulty), let expires_at else {
            throw VerificationError.invalid
        }
        let expiry = Date(timeIntervalSince1970: Double(expires_at) / 1000)
        let deadline = ProcessInfo.processInfo.systemUptime + min(15, expiry.timeIntervalSinceNow)
        let prefix = String(UUID().uuidString.prefix(8))
        var index = 0
        while ProcessInfo.processInfo.systemUptime < deadline {
            let nonce = prefix + String(index, radix: 36)
            let digest = SHA256.hash(data: Data((challenge + ":" + nonce).utf8))
            let head = digest.prefix(3).reduce(UInt32(0)) { ($0 << 8) | UInt32($1) }
            if head >> (24 - difficulty) == 0 {
                return ["challenge": challenge, "pow_nonce": nonce]
            }
            index += 1
        }
        throw VerificationError.expired
    }
}
