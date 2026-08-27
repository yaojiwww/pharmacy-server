package pharmacy_server

import std.convert.*
import std.collection.*
import std.database.sql.*
import stdx.encoding.json.*
import soulsoft_web_http.*
import soulsoft_identity_claims.*

// POST /api/auth/register
public func handleRegister(request: HttpRequest, response: HttpResponse, ds: Datasource): Unit {
    let body = readRequestBody(request)
    let phone = jsonField(body, "phone")
    let password = jsonField(body, "password")
    var nickname = jsonField(body, "nickname")

    if (phone.size != 11) {
        writeError(response, 400, 1001, "手机号格式不正确")
        return
    }
    if (password.size < 8) {
        writeError(response, 400, 1002, "口令至少 8 位")
        return
    }
    if (nickname.isEmpty()) {
        nickname = "药友"
    }

    let conn = ds.connect()
    try {
        if (phoneExists(conn, phone)) {
            writeError(response, 409, 1003, "该手机号已注册")
            return
        }
        let salt = newSalt()
        let hash = hashPassword(password, salt)
        let userId = insertUser(conn, phone, nickname, hash, salt)

        let data = JsonObject()
        data.put("userId", JsonInt(userId))
        writeOk(response, data)
    } finally {
        conn.close()
    }
}

// POST /api/auth/login
public func handleLogin(request: HttpRequest, response: HttpResponse, ds: Datasource): Unit {
    let body = readRequestBody(request)
    let phone = jsonField(body, "phone")
    let password = jsonField(body, "password")

    if (phone.isEmpty() || password.isEmpty()) {
        writeError(response, 400, 1001, "手机号与口令不能为空")
        return
    }

    let conn = ds.connect()
    try {
        match (findLoginInfo(conn, phone)) {
            case None =>
                // 用户不存在——但对外的说法与"口令错"完全一致
                writeError(response, 401, 2001, "手机号或口令不正确")
            case Some(info) =>
                if (!verifyPassword(password, info.salt, info.passwordHash)) {
                    writeError(response, 401, 2001, "手机号或口令不正确")
                } else {
                    let claims = ArrayList<Claim>()
                    claims.add(Claim("userId", "${info.userId}"))
                    claims.add(Claim(ClaimTypes.Name, info.nickname))
                    claims.add(Claim("phone", phone))

                    let data = JsonObject()
                    data.put("token", JsonString(issueToken(claims)))
                    data.put("expiresIn", JsonInt(JwtExpiresIn))
                    data.put("nickname", JsonString(info.nickname))
                    writeOk(response, data)
                }
        }
    } finally {
        conn.close()
    }
}

func parseIdOr(s: String, fallback: Int64): Int64 {
    try {
        return Int64.parse(s)
    } catch (_: Exception) {
        return fallback
    }
}

// GET /api/auth/me　（userIdStr 由 main.cj 从已校验的令牌中取出）
public func handleMe(userIdStr: String, response: HttpResponse, ds: Datasource): Unit {
    let userId = parseIdOr(userIdStr, -1)
    if (userId < 0) {
        writeError(response, 401, 2002, "令牌中缺少用户标识")
        return
    }

    let conn = ds.connect()
    try {
        match (findProfile(conn, userId)) {
            case None =>
                writeError(response, 404, 2003, "用户不存在或已被禁用")
            case Some(profile) =>
                let data = JsonObject()
                data.put("userId", JsonInt(userId))
                data.put("phone", JsonString(profile.phone))
                data.put("nickname", JsonString(profile.nickname))
                data.put("role", JsonInt(profile.role))
                writeOk(response, data)
        }
    } finally {
        conn.close()
    }
}
// Redis 键的命名约定，集中在这里定义，避免各处手写字符串拼错
public func smsKey(phone: String): String {
    return "sms:" + phone
}

public func revokedKey(jti: String): String {
    return "revoked:" + jti
}

// POST /api/auth/sms-code　发送验证码
public func handleSmsCode(request: HttpRequest, response: HttpResponse): Unit {
    let phone = jsonField(readRequestBody(request), "phone")
    if (phone.size != 11) {
        writeError(response, 400, 1001, "手机号格式不正确")
        return
    }

    let code = newSmsCode()
    let redis = createRedisClient()
    try {
        redis.setEx(smsKey(phone), 300, code)      // 5 分钟后自动消失
    } finally {
        redis.close()
    }

    let data = JsonObject()
    data.put("expiresIn", JsonInt(300))
    data.put("devCode", JsonString(code))          // ⚠ 仅供课堂实验，见下方注意框
    writeOk(response, data)
}

// POST /api/auth/login-by-code　验证码登录
public func handleLoginByCode(request: HttpRequest, response: HttpResponse, ds: Datasource): Unit {
    let body = readRequestBody(request)
    let phone = jsonField(body, "phone")
    let code = jsonField(body, "code")

    if (phone.isEmpty() || code.isEmpty()) {
        writeError(response, 400, 1001, "手机号与验证码不能为空")
        return
    }

    let redis = createRedisClient()
    var saved = ""
    try {
        saved = redis.get(smsKey(phone)) ?? ""
        if (saved.isEmpty()) {
            writeError(response, 401, 2004, "验证码已过期，请重新获取")
            return
        }
        if (!constantTimeEquals(code, saved)) {
            writeError(response, 401, 2005, "验证码不正确")
            return
        }
        redis.del(smsKey(phone))          // 用过即焚，一个码只能用一次
    } finally {
        redis.close()
    }

    let conn = ds.connect()
    try {
        match (findLoginInfo(conn, phone)) {
            case None =>
                writeError(response, 404, 2006, "该手机号尚未注册")
            case Some(info) =>
                let claims = ArrayList<Claim>()
                claims.add(Claim("userId", "${info.userId}"))
                claims.add(Claim(ClaimTypes.Name, info.nickname))
                claims.add(Claim("phone", phone))

                let data = JsonObject()
                data.put("token", JsonString(issueToken(claims)))
                data.put("expiresIn", JsonInt(JwtExpiresIn))
                data.put("nickname", JsonString(info.nickname))
                writeOk(response, data)
        }
    } finally {
        conn.close()
    }
}

// POST /api/auth/logout　退出登录（jti 由 main.cj 从已校验的令牌中取出）
public func handleLogout(jti: String, response: HttpResponse): Unit {
    if (jti.isEmpty()) {
        writeError(response, 400, 2007, "令牌中缺少编号，无法作废")
        return
    }
    let redis = createRedisClient()
    try {
        // 拉黑到令牌最长有效期为止：宁可多留一会儿，绝不能提前删掉
        redis.setEx(revokedKey(jti), JwtExpiresIn, "1")
    } finally {
        redis.close()
    }
    writeOk(response, JsonObject())
}

// 这张票是不是已经被作废了
public func isRevoked(jti: String): Bool {
    if (jti.isEmpty()) {
        return false
    }
    let redis = createRedisClient()
    try {
        return redis.exists(revokedKey(jti))
    } finally {
        redis.close()
    }
}