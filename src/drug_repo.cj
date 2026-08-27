package pharmacy_server

import std.collection.*
import std.database.sql.*
import mariadb.cdbc.*

// 列表里的药品：只带列表页需要显示的字段
public struct DrugBrief {
    public let id: Int64
    public let name: String
    public let spec: String
    public let priceFen: Int64
    public let stock: Int64
    public let sales: Int64
    public let isRx: Bool
    public let imageUrl: String

    public init(id: Int64, name: String, spec: String, priceFen: Int64,
                stock: Int64, sales: Int64, isRx: Bool, imageUrl: String) {
        this.id = id
        this.name = name
        this.spec = spec
        this.priceFen = priceFen
        this.stock = stock
        this.sales = sales
        this.isRx = isRx
        this.imageUrl = imageUrl
    }
}

// 详情页多出来的三段长文本
public struct DrugDetail {
    public let brief: DrugBrief
    public let genericName: String
    public let manufacturer: String
    public let unit: String
    public let indications: String
    public let usageDosage: String
    public let contraindication: String

    public init(brief: DrugBrief, genericName: String, manufacturer: String, unit: String,
                indications: String, usageDosage: String, contraindication: String) {
        this.brief = brief
        this.genericName = genericName
        this.manufacturer = manufacturer
        this.unit = unit
        this.indications = indications
        this.usageDosage = usageDosage
        this.contraindication = contraindication
    }
}

public struct CategoryItem {
    public let id: Int64
    public let name: String
    public let sortOrder: Int64

    public init(id: Int64, name: String, sortOrder: Int64) {
        this.id = id
        this.name = name
        this.sortOrder = sortOrder
    }
}

// 列表查询统一用这一串列，顺序固定，读的时候按位置取
const BRIEF_COLUMNS = "id, name, spec, CAST(ROUND(price * 100) AS SIGNED), stock, sales, is_rx, IFNULL(image_url, '')"

// ⚠ 整数列的取值方式仍然收敛在这一个函数里（与实训四同源）
func getInt(rs: QueryResult, index: Int64): Int64 {
    return rs.get<Int64>(index)
}

func getText(rs: QueryResult, index: Int64): String {
    return rs.getOrNull<String>(index) ?? ""
}

// 从当前行读出一个 DrugBrief，列顺序必须与 BRIEF_COLUMNS 一致
func readBrief(rs: QueryResult): DrugBrief {
    return DrugBrief(
        getInt(rs, 1),
        getText(rs, 2),
        getText(rs, 3),
        getInt(rs, 4),
        getInt(rs, 5),
        getInt(rs, 6),
        getInt(rs, 7) == 1,
        getText(rs, 8)
    )
}

public func listCategories(conn: Connection): ArrayList<CategoryItem> {
    let stmt = conn.prepareStatement(
        "SELECT id, name, sort_order FROM drug_category WHERE parent_id = 0 ORDER BY sort_order")
    let rs = stmt.query()
    let list = ArrayList<CategoryItem>()
    while (rs.next()) {
        list.add(CategoryItem(getInt(rs, 1), getText(rs, 2), getInt(rs, 3)))
    }
    return list
}

// 某分类下在售药品的总数；categoryId 为 0 表示不限分类
public func countDrugs(conn: Connection, categoryId: Int64): Int64 {
    let sql = if (categoryId > 0) {
        "SELECT COUNT(*) FROM drug WHERE status = 1 AND category_id = ?"
    } else {
        "SELECT COUNT(*) FROM drug WHERE status = 1"
    }
    let stmt = conn.prepareStatement(sql)
    if (categoryId > 0) {
        stmt.set(1, categoryId)
    }
    let rs = stmt.query()
    if (!rs.next()) {
        return 0
    }
    return getInt(rs, 1)
}

public func listDrugs(conn: Connection, categoryId: Int64,
                      offset: Int64, size: Int64): ArrayList<DrugBrief> {
    let where = if (categoryId > 0) {
        "WHERE status = 1 AND category_id = ?"
    } else {
        "WHERE status = 1"
    }
    // offset 与 size 已经是经过 queryInt 夹紧的 Int64，不可能携带 SQL 片段
    let stmt = conn.prepareStatement(
        "SELECT ${BRIEF_COLUMNS} FROM drug ${where} ORDER BY sales DESC, id ASC LIMIT ${size} OFFSET ${offset}")
    if (categoryId > 0) {
        stmt.set(1, categoryId)
    }
    let rs = stmt.query()
    let list = ArrayList<DrugBrief>()
    while (rs.next()) {
        list.add(readBrief(rs))
    }
    return list
}
// 把用户输入里的 LIKE 通配符转义掉
func escapeLike(raw: String): String {
    var out = ""
    for (ch in raw.toRuneArray()) {
        if (ch == r'\\' || ch == r'%' || ch == r'_') {
            out += "\\"
        }
        out += ch.toString()
    }
    return out
}

public func countSearch(conn: Connection, keyword: String): Int64 {
    let pattern = "%" + escapeLike(keyword) + "%"
    let stmt = conn.prepareStatement(
        "SELECT COUNT(*) FROM drug WHERE status = 1 AND (name LIKE ? OR generic_name LIKE ?)")
    stmt.set(1, pattern)
    stmt.set(2, pattern)
    let rs = stmt.query()
    if (!rs.next()) {
        return 0
    }
    return getInt(rs, 1)
}

public func searchDrugs(conn: Connection, keyword: String,
                        offset: Int64, size: Int64): ArrayList<DrugBrief> {
    let pattern = "%" + escapeLike(keyword) + "%"
    let stmt = conn.prepareStatement(
        "SELECT ${BRIEF_COLUMNS} FROM drug WHERE status = 1 AND (name LIKE ? OR generic_name LIKE ?) " +
        "ORDER BY sales DESC, id ASC LIMIT ${size} OFFSET ${offset}")
    stmt.set(1, pattern)
    stmt.set(2, pattern)
    let rs = stmt.query()
    let list = ArrayList<DrugBrief>()
    while (rs.next()) {
        list.add(readBrief(rs))
    }
    return list
}

// 搜索联想：只返回名称，最多 10 条
public func suggestDrugs(conn: Connection, keyword: String): ArrayList<String> {
    let pattern = escapeLike(keyword) + "%"     // 联想用前缀匹配，走得动索引
    let stmt = conn.prepareStatement(
        "SELECT name FROM drug WHERE status = 1 AND name LIKE ? ORDER BY sales DESC LIMIT 10")
    stmt.set(1, pattern)
    let rs = stmt.query()
    let list = ArrayList<String>()
    while (rs.next()) {
        list.add(getText(rs, 1))
    }
    return list
}

public func findDrugDetail(conn: Connection, id: Int64): ?DrugDetail {
    let stmt = conn.prepareStatement(
        "SELECT ${BRIEF_COLUMNS}, generic_name, manufacturer, unit, " +
        "IFNULL(indications, ''), IFNULL(usage_dosage, ''), IFNULL(contraindication, '') " +
        "FROM drug WHERE id = ? AND status = 1")
    stmt.set(1, id)
    let rs = stmt.query()
    if (!rs.next()) {
        return None
    }
    return DrugDetail(
        readBrief(rs),
        getText(rs, 9), getText(rs, 10), getText(rs, 11),
        getText(rs, 12), getText(rs, 13), getText(rs, 14)
    )
}

// 首页用：销量前 N
public func listHot(conn: Connection, size: Int64): ArrayList<DrugBrief> {
    let stmt = conn.prepareStatement(
        "SELECT ${BRIEF_COLUMNS} FROM drug WHERE status = 1 ORDER BY sales DESC, id ASC LIMIT ${size}")
    let rs = stmt.query()
    let list = ArrayList<DrugBrief>()
    while (rs.next()) {
        list.add(readBrief(rs))
    }
    return list
}

// 首页用：最新上架 N
public func listNew(conn: Connection, size: Int64): ArrayList<DrugBrief> {
    let stmt = conn.prepareStatement(
        "SELECT ${BRIEF_COLUMNS} FROM drug WHERE status = 1 ORDER BY created_at DESC, id DESC LIMIT ${size}")
    let rs = stmt.query()
    let list = ArrayList<DrugBrief>()
    while (rs.next()) {
        list.add(readBrief(rs))
    }
    return list
}