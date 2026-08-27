package pharmacy_server

import soulsoft_web_http.*
import soulsoft_web_routing.*
import soulsoft_web_hosting.*
import soulsoft_web_authentication.*
import soulsoft_web_authentication_jwtbearer.*
import soulsoft_web_authorization.*
import soulsoft_extensions_injection.*

main(args: Array<String>): Int64 {
    // 启动即建立数据源；环境变量缺失会在这里直接抛异常，服务起不来
    let ds = createDataSource()

    let builder = WebHost.createBuilder(args)
    builder.configuration["HTTP_PORTS"] = "8080"
    builder.services.addRouting()

    // 注册 JWT Bearer 认证方案
    builder.services.addAuthentication(JwtBearerDefaults.Scheme)
        .addJwtBearer(JwtBearerDefaults.Scheme) { options =>
            options.tokenValidationParameters = jwtValidationParameters()
            options.includeErrorDetails = true
        }
    builder.services.addAuthorization()

    let app = builder.build()
    app.useRouting()
    app.useAuthentication()   // 先认证：你是谁
    app.useAuthorization()    // 再授权：允不允许

    app.mapGet("/hello") { ctx =>
        ctx.response.contentType = "text/plain; charset=utf-8"
        ctx.response.write("智慧药房后端已就绪")
    }

    app.mapPost("/api/auth/register") { ctx =>
        handleRegister(ctx.request, ctx.response, ds)
    }

    app.mapPost("/api/auth/login") { ctx =>
        handleLogin(ctx.request, ctx.response, ds)
    }
    app.mapPost("/api/auth/sms-code") { ctx =>
        handleSmsCode(ctx.request, ctx.response)
    }

    app.mapPost("/api/auth/login-by-code") { ctx =>
        handleLoginByCode(ctx.request, ctx.response, ds)
    }

    app.mapGet("/api/auth/me") { ctx =>
        // 身份只能来自校验通过的令牌
        var userId = ""
        var jti = ""
        for (identity in ctx.user.identities) {
            for (claim in identity.claims) {
                if (claim.`type` == "userId") {
                    userId = claim.value
                }
                if (claim.`type` == "jti") {
                    jti = claim.value
                }
            }
        }
        if (isRevoked(jti)) {
            writeError(ctx.response, 401, 2008, "令牌已失效，请重新登录")
        } else {
            handleMe(userId, ctx.response, ds)
        }
    }.requireAuthorization()

    app.mapPost("/api/auth/logout") { ctx =>
        var jti = ""
        for (identity in ctx.user.identities) {
            for (claim in identity.claims) {
                if (claim.`type` == "jti") {
                    jti = claim.value
                }
            }
        }
        handleLogout(jti, ctx.response)
    }.requireAuthorization()

    app.run()
    return 0
}
