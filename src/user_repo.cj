package pharmacy_server

import std.database.sql.*
import mariadb.cdbc.*

// 登录所需的用户信息
public struct LoginInfo {
    public let userId: Int64
    public let nickname: String
    public let passwordHash: String
    public let salt: String

    public init(userId: Int64, nickname: String, passwordHash: String, salt: String) {
        this.userId = userId
        this.nickname = nickname
        this.passwordHash = passwordHash
        this.salt = salt
    }
}

// 对外展示的用户资料
public struct UserProfile {
    public let phone: String
    public let nickname: String
    public let role: Int64

    public init(phone: String, nickname: String, role: Int64) {
        this.phone = phone
        this.nickname = nickname
        this.role = role
    }
}

// ⚠ 整数列的取值方式收敛在这一个函数里：若驱动的整数类型与此不符，只改这里
func getInt(rs: QueryResult, index: Int64): Int64 {
    return rs.get<Int64>(index)
}

public func phoneExists(conn: Connection, phone: String): Bool {
    let stmt = conn.prepareStatement("SELECT phone FROM sys_user WHERE phone = ?")
    stmt.set(1, phone)
    return stmt.query().next()
}

public func insertUser(conn: Connection, phone: String, nickname: String,
                       passwordHash: String, salt: String): Int64 {
    let stmt = conn.prepareStatement(
        "INSERT INTO sys_user (phone, nickname, password_hash, password_salt) VALUES (?, ?, ?, ?)")
    stmt.set(1, phone)
    stmt.set(2, nickname)
    stmt.set(3, passwordHash)
    stmt.set(4, salt)
    return stmt.update().lastInsertId
}

public func findLoginInfo(conn: Connection, phone: String): ?LoginInfo {
    let stmt = conn.prepareStatement(
        "SELECT id, nickname, password_hash, password_salt FROM sys_user WHERE phone = ? AND status = 1")
    stmt.set(1, phone)
    let rs = stmt.query()
    if (!rs.next()) {
        return None
    }
    return LoginInfo(
        getInt(rs, 1),
        rs.getOrNull<String>(2) ?? "",
        rs.getOrNull<String>(3) ?? "",
        rs.getOrNull<String>(4) ?? ""
    )
}

public func findProfile(conn: Connection, userId: Int64): ?UserProfile {
    let stmt = conn.prepareStatement(
        "SELECT phone, nickname, role FROM sys_user WHERE id = ? AND status = 1")
    stmt.set(1, userId)
    let rs = stmt.query()
    if (!rs.next()) {
        return None
    }
    return UserProfile(
        rs.getOrNull<String>(1) ?? "",
        rs.getOrNull<String>(2) ?? "",
        getInt(rs, 3)
    )
}
