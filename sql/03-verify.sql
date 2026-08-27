-- ============================================================
-- 智慧药房　建库结果抽查脚本
-- 执行：mysql -u root -p --default-character-set=utf8mb4 pharmacy < 03-verify.sql
-- 用途：一次性打出实训三验收清单所需的全部数字
-- ============================================================

USE pharmacy;

SELECT '=== 1. 表数量（应为 15） ===' AS 抽查项;
SELECT COUNT(*) AS 表数量
FROM information_schema.tables
WHERE table_schema = 'pharmacy';

SELECT '=== 2. 各表行数 ===' AS 抽查项;
SELECT '药品分类 drug_category' AS 表名, COUNT(*) AS 行数, '应为 8'  AS 期望 FROM drug_category
UNION ALL SELECT '药品 drug',         COUNT(*), '应为 34' FROM drug
UNION ALL SELECT '科室 department',   COUNT(*), '应为 8'  FROM department
UNION ALL SELECT '医生 doctor',       COUNT(*), '应为 16' FROM doctor
UNION ALL SELECT '设备 device',       COUNT(*), '应为 8'  FROM device
UNION ALL SELECT '环境记录 env_record', COUNT(*), '应为 24' FROM env_record
UNION ALL SELECT '用户 sys_user',     COUNT(*), '应为 0（故意为空）' FROM sys_user;

SELECT '=== 3. 中文是否正常（不是问号或乱码） ===' AS 抽查项;
SELECT id, name AS 药品名, manufacturer AS 厂家, price AS 单价
FROM drug ORDER BY id LIMIT 5;

SELECT '=== 4. 字符集是否为 utf8mb4 ===' AS 抽查项;
SELECT table_name AS 表名, table_collation AS 排序规则
FROM information_schema.tables
WHERE table_schema = 'pharmacy' AND table_name IN ('drug', 'sys_user');

SELECT '=== 5. 按分类统计药品数 ===' AS 抽查项;
SELECT c.id, c.name AS 分类, COUNT(d.id) AS 药品数
FROM drug_category c LEFT JOIN drug d ON d.category_id = c.id
GROUP BY c.id, c.name ORDER BY c.sort_order;

SELECT '=== 6. 处方药与非处方药各多少 ===' AS 抽查项;
SELECT CASE is_rx WHEN 1 THEN '处方药' ELSE '非处方药(OTC)' END AS 类型,
       COUNT(*) AS 数量
FROM drug GROUP BY is_rx;

SELECT '=== 7. 每个科室的医生数（应各为 2） ===' AS 抽查项;
SELECT dp.name AS 科室, COUNT(dr.id) AS 医生数
FROM department dp LEFT JOIN doctor dr ON dr.department_id = dp.id
GROUP BY dp.id, dp.name ORDER BY dp.sort_order;

SELECT '=== 8. 各库区最高温湿度（实训九告警用） ===' AS 抽查项;
SELECT zone AS 库区, MAX(temperature) AS 最高温度, MAX(humidity) AS 最高湿度, COUNT(*) AS 采样点
FROM env_record GROUP BY zone;
