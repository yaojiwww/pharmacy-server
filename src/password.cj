package pharmacy_server

import std.crypto.digest.*
import stdx.crypto.digest.*
import stdx.crypto.crypto.*
import stdx.encoding.hex.*

// 迭代次数：越大越慢——对我们慢一点点，对攻击者慢一万倍
public const PBKDF2_ITERATIONS: Int64 = 10000
public const SALT_SIZE: Int64 = 16

public func newSalt(): String {
    return randomHex(SALT_SIZE)
}

// 简化版 PBKDF2-HMAC-SHA256
// 口令当密钥、盐值当消息，反复迭代，每轮结果逐位异或累加
public func hashPassword(password: String, saltHex: String): String {
    let pwdBytes = password.toArray()
    var u = digest(HMAC(pwdBytes, HashType.SHA256), saltHex.toArray())
    let acc = u.clone()
    var i = 1
    while (i < PBKDF2_ITERATIONS) {
        u = digest(HMAC(pwdBytes, HashType.SHA256), u)
        var j = 0
        while (j < acc.size) {
            acc[j] = acc[j] ^ u[j]
            j++
        }
        i++
    }
    return toHexString(acc)
}

// 定长比较：不因为"第几位开始不同"而提前返回
public func constantTimeEquals(a: String, b: String): Bool {
    if (a.size != b.size) {
        return false
    }
    let x = a.toArray()
    let y = b.toArray()
    var diff: Byte = 0
    var i = 0
    while (i < x.size) {
        diff |= (x[i] ^ y[i])
        i++
    }
    return diff == 0
}

// 校验：用同一个盐重算一遍，比对结果
public func verifyPassword(password: String, saltHex: String, expectedHex: String): Bool {
    return constantTimeEquals(hashPassword(password, saltHex), expectedHex)
}

// 生成指定字节数的随机数据，返回十六进制字符串
public func randomHex(byteCount: Int64): String {
    let bytes = Array<Byte>(byteCount, repeat: 0)
    SecureRandom().nextBytes(bytes)
    return toHexString(bytes)
}

// 令牌的唯一编号
public func newJti(): String {
    return randomHex(16)
}

// 六位数字验证码
public func newSmsCode(): String {
    let bytes = Array<Byte>(4, repeat: 0)
    SecureRandom().nextBytes(bytes)
    var n: Int64 = 0
    var i = 0
    while (i < bytes.size) {
        n = (n * 256 + Int64(bytes[i])) % 1000000
        i++
    }
    var text = n.toString()
    while (text.size < 6) {
        text = "0" + text        // 不足六位前面补零
    }
    return text
}