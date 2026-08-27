-- ============================================================
-- 智慧药房　建表脚本
-- 适用：MySQL 8.0.45
-- 执行：mysql -u root -p < 01-schema.sql
-- 说明：本脚本可重复执行（先 DROP 后 CREATE），执行后原有数据会全部丢失。
-- ============================================================

CREATE DATABASE IF NOT EXISTS pharmacy
    DEFAULT CHARACTER SET utf8mb4
    COLLATE utf8mb4_0900_ai_ci;

USE pharmacy;

SET NAMES utf8mb4;

DROP TABLE IF EXISTS prescription_item;
DROP TABLE IF EXISTS prescription;
DROP TABLE IF EXISTS consult_message;
DROP TABLE IF EXISTS consultation;
DROP TABLE IF EXISTS doctor;
DROP TABLE IF EXISTS department;
DROP TABLE IF EXISTS order_item;
DROP TABLE IF EXISTS orders;
DROP TABLE IF EXISTS cart_item;
DROP TABLE IF EXISTS drug;
DROP TABLE IF EXISTS drug_category;
DROP TABLE IF EXISTS env_record;
DROP TABLE IF EXISTS device;
DROP TABLE IF EXISTS operation_log;
DROP TABLE IF EXISTS sys_user;

-- ------------------------------------------------------------
-- 一、认证域（实训四）
-- ------------------------------------------------------------

-- 用户表
CREATE TABLE sys_user (
    id            BIGINT       NOT NULL AUTO_INCREMENT COMMENT '用户ID',
    phone         VARCHAR(20)  NOT NULL                COMMENT '手机号，登录账号',
    nickname      VARCHAR(50)  NOT NULL DEFAULT ''     COMMENT '昵称',
    password_hash VARCHAR(128) NOT NULL                COMMENT '口令哈希值，绝不存明文',
    password_salt VARCHAR(64)  NOT NULL                COMMENT '每用户独立的盐值',
    role          TINYINT      NOT NULL DEFAULT 0      COMMENT '角色：0=普通用户，1=内部员工',
    avatar_url    VARCHAR(255)          DEFAULT NULL   COMMENT '头像地址',
    status        TINYINT      NOT NULL DEFAULT 1      COMMENT '状态：0=禁用，1=正常',
    created_at    DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at    DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (id),
    UNIQUE KEY uk_phone (phone)
) ENGINE = InnoDB COMMENT = '用户表';

-- 操作日志表（实训八：管理类操作留痕）
CREATE TABLE operation_log (
    id         BIGINT       NOT NULL AUTO_INCREMENT,
    user_id    BIGINT                DEFAULT NULL COMMENT '操作人，未登录时为空',
    action     VARCHAR(50)  NOT NULL              COMMENT '动作，如 device.switch',
    target     VARCHAR(100) NOT NULL DEFAULT ''   COMMENT '操作对象',
    detail     VARCHAR(255) NOT NULL DEFAULT ''   COMMENT '补充说明',
    ip         VARCHAR(45)  NOT NULL DEFAULT ''   COMMENT '来源IP',
    created_at DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (id),
    KEY idx_user_time (user_id, created_at)
) ENGINE = InnoDB COMMENT = '操作日志表';

-- ------------------------------------------------------------
-- 二、药品域（实训五）
-- ------------------------------------------------------------

-- 药品分类表
CREATE TABLE drug_category (
    id         BIGINT       NOT NULL AUTO_INCREMENT,
    name       VARCHAR(50)  NOT NULL              COMMENT '分类名称',
    parent_id  BIGINT       NOT NULL DEFAULT 0    COMMENT '父分类ID，0=顶级',
    icon_url   VARCHAR(255)          DEFAULT NULL COMMENT '分类图标',
    sort_order INT          NOT NULL DEFAULT 0    COMMENT '排序值，越小越靠前',
    created_at DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (id),
    KEY idx_parent (parent_id)
) ENGINE = InnoDB COMMENT = '药品分类表';

-- 药品表
CREATE TABLE drug (
    id            BIGINT         NOT NULL AUTO_INCREMENT,
    category_id   BIGINT         NOT NULL              COMMENT '所属分类',
    name          VARCHAR(100)   NOT NULL              COMMENT '商品名',
    generic_name  VARCHAR(100)   NOT NULL DEFAULT ''   COMMENT '通用名',
    spec          VARCHAR(100)   NOT NULL DEFAULT ''   COMMENT '规格',
    manufacturer  VARCHAR(100)   NOT NULL DEFAULT ''   COMMENT '生产厂家',
    unit          VARCHAR(20)    NOT NULL DEFAULT '盒' COMMENT '计量单位',
    price         DECIMAL(10, 2) NOT NULL              COMMENT '单价（元）',
    stock         INT            NOT NULL DEFAULT 0    COMMENT '库存数量',
    sales         INT            NOT NULL DEFAULT 0    COMMENT '累计销量',
    is_rx         TINYINT        NOT NULL DEFAULT 0    COMMENT '是否处方药：0=否(OTC)，1=是',
    image_url     VARCHAR(255)            DEFAULT NULL COMMENT '药品图片',
    indications   TEXT                                 COMMENT '适应症（教学虚构数据）',
    usage_dosage  TEXT                                 COMMENT '用法用量（教学虚构数据）',
    contraindication TEXT                              COMMENT '禁忌（教学虚构数据）',
    status        TINYINT        NOT NULL DEFAULT 1    COMMENT '状态：0=下架，1=在售',
    created_at    DATETIME       NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at    DATETIME       NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (id),
    KEY idx_category (category_id),
    KEY idx_status_sales (status, sales),
    KEY idx_name (name)
) ENGINE = InnoDB COMMENT = '药品表';

-- ------------------------------------------------------------
-- 三、购物车与订单域（实训六）
-- ------------------------------------------------------------

-- 购物车表
CREATE TABLE cart_item (
    id         BIGINT   NOT NULL AUTO_INCREMENT,
    user_id    BIGINT   NOT NULL,
    drug_id    BIGINT   NOT NULL,
    quantity   INT      NOT NULL DEFAULT 1 COMMENT '数量',
    checked    TINYINT  NOT NULL DEFAULT 1 COMMENT '是否勾选：0=否，1=是',
    created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (id),
    UNIQUE KEY uk_user_drug (user_id, drug_id)
) ENGINE = InnoDB COMMENT = '购物车表';

-- 订单表（表名用 orders：order 是 SQL 关键字）
CREATE TABLE orders (
    id           BIGINT         NOT NULL AUTO_INCREMENT,
    order_no     VARCHAR(32)    NOT NULL              COMMENT '订单号，对外展示',
    user_id      BIGINT         NOT NULL,
    total_amount DECIMAL(10, 2) NOT NULL              COMMENT '订单总额',
    status       TINYINT        NOT NULL DEFAULT 0    COMMENT '0=待支付，1=已支付待取药，2=已取药，3=已取消',
    pickup_code  VARCHAR(8)              DEFAULT NULL COMMENT '取药码，支付后生成',
    remark       VARCHAR(255)   NOT NULL DEFAULT ''   COMMENT '备注',
    paid_at      DATETIME                DEFAULT NULL COMMENT '支付时间',
    picked_at    DATETIME                DEFAULT NULL COMMENT '取药时间',
    created_at   DATETIME       NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at   DATETIME       NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (id),
    UNIQUE KEY uk_order_no (order_no),
    KEY idx_user_status (user_id, status)
) ENGINE = InnoDB COMMENT = '订单表';

-- 订单明细表
CREATE TABLE order_item (
    id        BIGINT         NOT NULL AUTO_INCREMENT,
    order_id  BIGINT         NOT NULL,
    drug_id   BIGINT         NOT NULL,
    drug_name VARCHAR(100)   NOT NULL            COMMENT '下单时的药品名称快照',
    spec      VARCHAR(100)   NOT NULL DEFAULT '' COMMENT '下单时的规格快照',
    price     DECIMAL(10, 2) NOT NULL            COMMENT '下单时的单价快照',
    quantity  INT            NOT NULL,
    subtotal  DECIMAL(10, 2) NOT NULL            COMMENT '小计 = price * quantity',
    PRIMARY KEY (id),
    KEY idx_order (order_id)
) ENGINE = InnoDB COMMENT = '订单明细表';

-- ------------------------------------------------------------
-- 四、问诊与处方域（实训七）
-- ------------------------------------------------------------

-- 科室表
CREATE TABLE department (
    id          BIGINT       NOT NULL AUTO_INCREMENT,
    name        VARCHAR(50)  NOT NULL,
    description VARCHAR(255) NOT NULL DEFAULT '',
    icon_url    VARCHAR(255)          DEFAULT NULL,
    sort_order  INT          NOT NULL DEFAULT 0,
    PRIMARY KEY (id)
) ENGINE = InnoDB COMMENT = '科室表';

-- 医生表
CREATE TABLE doctor (
    id            BIGINT       NOT NULL AUTO_INCREMENT,
    department_id BIGINT       NOT NULL,
    name          VARCHAR(50)  NOT NULL,
    title         VARCHAR(50)  NOT NULL DEFAULT '' COMMENT '职称',
    avatar_url    VARCHAR(255)          DEFAULT NULL,
    good_at       VARCHAR(255) NOT NULL DEFAULT '' COMMENT '擅长领域',
    introduction  TEXT                             COMMENT '简介',
    consult_count INT          NOT NULL DEFAULT 0  COMMENT '接诊量',
    status        TINYINT      NOT NULL DEFAULT 1  COMMENT '0=停诊，1=出诊',
    PRIMARY KEY (id),
    KEY idx_department (department_id)
) ENGINE = InnoDB COMMENT = '医生表';

-- 问诊会话表
CREATE TABLE consultation (
    id         BIGINT   NOT NULL AUTO_INCREMENT,
    user_id    BIGINT   NOT NULL,
    doctor_id  BIGINT            DEFAULT NULL COMMENT 'AI 问诊时为空',
    type       TINYINT  NOT NULL DEFAULT 0    COMMENT '0=AI问诊，1=医生问诊',
    title      VARCHAR(100) NOT NULL DEFAULT '' COMMENT '会话标题，取首条提问',
    status     TINYINT  NOT NULL DEFAULT 0    COMMENT '0=进行中，1=已结束',
    created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    ended_at   DATETIME          DEFAULT NULL,
    PRIMARY KEY (id),
    KEY idx_user_time (user_id, created_at)
) ENGINE = InnoDB COMMENT = '问诊会话表';

-- 问诊消息表
CREATE TABLE consult_message (
    id              BIGINT   NOT NULL AUTO_INCREMENT,
    consultation_id BIGINT   NOT NULL,
    sender          TINYINT  NOT NULL COMMENT '0=用户，1=医生或AI',
    content         TEXT     NOT NULL,
    created_at      DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (id),
    KEY idx_consultation (consultation_id, created_at)
) ENGINE = InnoDB COMMENT = '问诊消息表';

-- 处方表
CREATE TABLE prescription (
    id              BIGINT   NOT NULL AUTO_INCREMENT,
    consultation_id BIGINT            DEFAULT NULL COMMENT '来源会话',
    user_id         BIGINT   NOT NULL,
    doctor_id       BIGINT            DEFAULT NULL COMMENT 'AI 建议时为空',
    diagnosis       TEXT              COMMENT '诊断结论',
    advice          TEXT              COMMENT '医嘱',
    status          TINYINT  NOT NULL DEFAULT 0 COMMENT '0=未使用，1=已购药，2=已过期',
    created_at      DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    expire_at       DATETIME          DEFAULT NULL COMMENT '有效期截止',
    PRIMARY KEY (id),
    KEY idx_user (user_id)
) ENGINE = InnoDB COMMENT = '处方表';

-- 处方明细表
CREATE TABLE prescription_item (
    id              BIGINT       NOT NULL AUTO_INCREMENT,
    prescription_id BIGINT       NOT NULL,
    drug_id         BIGINT       NOT NULL,
    drug_name       VARCHAR(100) NOT NULL            COMMENT '开方时的药品名称快照',
    quantity        INT          NOT NULL DEFAULT 1,
    usage_note      VARCHAR(255) NOT NULL DEFAULT '' COMMENT '用法说明',
    PRIMARY KEY (id),
    KEY idx_prescription (prescription_id)
) ENGINE = InnoDB COMMENT = '处方明细表';

-- ------------------------------------------------------------
-- 五、智能控制域（实训八）
-- ------------------------------------------------------------

-- 设备表
CREATE TABLE device (
    id         BIGINT      NOT NULL AUTO_INCREMENT,
    name       VARCHAR(50) NOT NULL              COMMENT '设备名称',
    type       VARCHAR(30) NOT NULL              COMMENT '类型：空调/除湿机/照明/监控',
    zone       VARCHAR(30) NOT NULL              COMMENT '所在库区',
    status     TINYINT     NOT NULL DEFAULT 0    COMMENT '0=关闭，1=开启',
    online     TINYINT     NOT NULL DEFAULT 1    COMMENT '0=离线，1=在线',
    updated_at DATETIME    NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (id),
    KEY idx_zone (zone)
) ENGINE = InnoDB COMMENT = '设备表';

-- 环境记录表
CREATE TABLE env_record (
    id          BIGINT        NOT NULL AUTO_INCREMENT,
    zone        VARCHAR(30)   NOT NULL           COMMENT '库区',
    temperature DECIMAL(4, 1) NOT NULL           COMMENT '温度（摄氏度）',
    humidity    DECIMAL(4, 1) NOT NULL           COMMENT '相对湿度（%）',
    recorded_at DATETIME      NOT NULL           COMMENT '采集时间',
    PRIMARY KEY (id),
    KEY idx_zone_time (zone, recorded_at)
) ENGINE = InnoDB COMMENT = '环境记录表';
