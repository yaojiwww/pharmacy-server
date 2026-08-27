package pharmacy_server        // 原来是 package redis_smoke

import std.net.*
import std.io.*
import std.time.*
import std.convert.*
import std.collection.*

// Redis 的一次回复，只有这几种形状——正好用 enum 表达
public enum RedisReply {
    | Status(String)      // +OK        简单字符串
    | Err(String)         // -ERR ...   错误
    | Number(Int64)       // :300       整数
    | Bulk(?String)       // $6\r\n...  批量字符串；None 表示键不存在
}

public class RedisClient {
    private let socket: TcpSocket

    public init(host: String, port: UInt16) {
        this.socket = TcpSocket(host, port)
        this.socket.readTimeout = 3 * Duration.second
        this.socket.writeTimeout = 3 * Duration.second
        this.socket.connect()
    }

    // 把一条命令编成 RESP 数组
    //   SETEX k 300 v  →  *4\r\n$5\r\nSETEX\r\n$1\r\nk\r\n$3\r\n300\r\n$1\r\nv\r\n
    private static func encode(args: Array<String>): Array<Byte> {
        let dollar = "$"
        var text = "*" + args.size.toString() + "\r\n"
        for (arg in args) {
            // 注意：这里取的是【字节数】，不是字符个数
            let byteLen = arg.toArray().size
            text = text + dollar + byteLen.toString() + "\r\n" + arg + "\r\n"
        }
        return text.toArray()
    }

    public func close(): Unit {
        socket.close()
    }

    // 读一行（以 \r\n 结尾），拆成「首字符 + 剩余内容」两部分
    private func readLine(): (Byte, String) {
        let one = Array<Byte>(1, repeat: 0)
        let line = ArrayList<Byte>()
        var sawCR = false
        while (true) {
            let n = socket.read(one)
            if (n <= 0) {
                throw Exception("Redis 连接已断开")
            }
            let b = one[0]
            if (b == 13) {              // '\r'
                sawCR = true
                continue
            }
            if (b == 10 && sawCR) {     // '\n'，且前一个是 '\r'
                break
            }
            sawCR = false
            line.add(b)
        }
        let all = line.toArray()
        if (all.size == 0) {
            throw Exception("Redis 返回了空行")
        }
        // 第一个字节是类型标志，其余是内容
        let rest = ArrayList<Byte>()
        var i = 1
        while (i < all.size) {
            rest.add(all[i])
            i++
        }
        return (all[0], String.fromUtf8(rest.toArray()))
    }

    // 精确读满 buf.size 个字节，一个都不多、一个都不少
    private func readFully(buf: Array<Byte>): Unit {
        let one = Array<Byte>(1, repeat: 0)
        var got = 0
        while (got < buf.size) {
            let n = socket.read(one)
            if (n <= 0) {
                throw Exception("Redis 连接已断开")
            }
            buf[got] = one[0]
            got++
        }
    }

    private static func toInt(text: String, fallback: Int64): Int64 {
        try {
            return Int64.parse(text)
        } catch (_: Exception) {
            return fallback
        }
    }

    // 批量字符串：头一行给的是长度，接着读这么多字节，再吃掉结尾的 \r\n
    private func readBulk(len: Int64): RedisReply {
        if (len < 0) {
            return Bulk(None)          // $-1 表示这个键不存在
        }
        let data = Array<Byte>(len, repeat: 0)
        readFully(data)
        let crlf = Array<Byte>(2, repeat: 0)
        readFully(crlf)
        return Bulk(Some(String.fromUtf8(data)))
    }

    // 发一条命令，读回一条回复
    public func send(args: Array<String>): RedisReply {
        socket.write(RedisClient.encode(args))
        socket.flush()

        let (head, body) = readLine()
        if (head == 43) {              // '+'
            return Status(body)
        }
        if (head == 45) {              // '-'
            return Err(body)
        }
        if (head == 58) {              // ':'
            return Number(RedisClient.toInt(body, 0))
        }
        if (head == 36) {              // '$'
            return readBulk(RedisClient.toInt(body, -1))
        }
        throw Exception("无法识别的回复类型，首字节为 ${head}")
    }
    public func ping(): String {
        match (send(["PING"])) {
            case Status(s) => return s
            case Err(e) => throw Exception("Redis 报错：${e}")
            case _ => throw Exception("PING 返回了意外的回复类型")
        }
    }

    // 存一个带过期时间的键：seconds 秒后自动消失
    public func setEx(key: String, seconds: Int64, value: String): Unit {
        match (send(["SETEX", key, seconds.toString(), value])) {
            case Status(_) => ()
            case Err(e) => throw Exception("Redis 报错：${e}")
            case _ => throw Exception("SETEX 返回了意外的回复类型")
        }
    }

    // 取值；键不存在时返回 None
    public func get(key: String): ?String {
        match (send(["GET", key])) {
            case Bulk(v) => return v
            case Err(e) => throw Exception("Redis 报错：${e}")
            case _ => throw Exception("GET 返回了意外的回复类型")
        }
    }

    public func del(key: String): Int64 {
        match (send(["DEL", key])) {
            case Number(n) => return n
            case Err(e) => throw Exception("Redis 报错：${e}")
            case _ => throw Exception("DEL 返回了意外的回复类型")
        }
    }

    public func exists(key: String): Bool {
        match (send(["EXISTS", key])) {
            case Number(n) => return n > 0
            case Err(e) => throw Exception("Redis 报错：${e}")
            case _ => throw Exception("EXISTS 返回了意外的回复类型")
        }
    }

    public func ttl(key: String): Int64 {
        match (send(["TTL", key])) {
            case Number(n) => return n
            case Err(e) => throw Exception("Redis 报错：${e}")
            case _ => throw Exception("TTL 返回了意外的回复类型")
        }
    }
}
