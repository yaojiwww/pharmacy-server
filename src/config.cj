package pharmacy_server

import std.env.*
import std.time.*
import std.collection.*
import std.database.sql.*
import mariadb.cdbc.*
import soulsoft_identity_claims.*
import soulsoft_identity_tokens.*
import soulsoft_identity_tokens_jwt.*
import std.convert.* //实训五新增

public const JwtIssuer = "smart-pharmacy"
public const JwtAudience = "smart-pharmacy-app"
public const JwtExpiresIn: Int64 = 604800   // 7 天，单位秒

// 所有秘密只从环境变量来；读不到就立刻失败，绝不给默认值
public func mustGetEnv(key: String): String {
    let value = match (getVariable(key)) {
        case Some(s) => s
        case None => ""
    }
    if (value.isEmpty()) {
        throw Exception("缺少环境变量 ${key}，请设置后重开终端")
    }
    return value
}

public func createDataSource(): Datasource {
    let host = mustGetEnv("PHARMACY_DB_HOST")
    let user = mustGetEnv("PHARMACY_DB_USER")
    let password = mustGetEnv("PHARMACY_DB_PASSWORD")
    let database = mustGetEnv("PHARMACY_DB_NAME")

    let driver = DriverManager.getDriver("mariadb").getOrThrow()
    return driver.open(
        "mariadb://${host}",
        [("username", user), ("password", password), ("database", database)]
    )
}

public func createRedisClient(): RedisClient {
    let host = mustGetEnv("PHARMACY_REDIS_HOST")
    let port = UInt16(Int64.parse(mustGetEnv("PHARMACY_REDIS_PORT")))
    return RedisClient(host, port)
}

func jwtSigningKey(): SymmetricSecurityKey {
    return SymmetricSecurityKey(mustGetEnv("PHARMACY_JWT_SECRET").toArray())
}

public func jwtValidationParameters(): TokenValidationParameters {
    let params = TokenValidationParameters()
    params.validateIssuer = true
    params.validateAudience = true
    params.validateLifetime = true
    params.requireExpirationTime = true
    params.validIssuers = [JwtIssuer]
    params.validAudiences = [JwtAudience]
    params.issuerSigningKeys = [jwtSigningKey()]
    return params
}

public func issueToken(claims: ArrayList<Claim>): String {
    let desc = SecurityTokenDescriptor(SigningCredentials(jwtSigningKey(), SecurityAlgorithms.HmacSha256))
    desc.issuer = Some(JwtIssuer)
    desc.audience = Some(JwtAudience)
    desc.issuedAt = Some(DateTime.nowUTC())
    desc.expires = Some(DateTime.nowUTC().addSeconds(JwtExpiresIn))
    claims.add(Claim("jti", newJti()))     // 给这张票一个唯一编号
    desc.claims = claims
    return JwtSecurityTokenHandler().createEncodedJwt(desc)
}
