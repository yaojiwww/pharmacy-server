#!/bin/bash
set -e

PROJECT_DIR="$(cd "$(dirname "$0")" && pwd)"
SPIRE_SRC="${SPIRE_PATH:-/Users/yaojiwww/Developer/spire/}"

IMAGE_NAME="pharmacy-server-builder"
CONTAINER_NAME="pharmacy-server"
PORT="${PORT:-8080}"
MODE="${1:-build}"

build() {
    echo "=== 准备依赖库 ==="
    rm -rf "$PROJECT_DIR/spire"
    mkdir -p "$PROJECT_DIR/spire"

    # 复制天擎框架依赖
    # 复制所有 soulsoft_* 模块（含传递依赖，避免逐个追依赖闭包）
    for dep in "$SPIRE_SRC"/soulsoft_*; do
        if [ -d "$dep" ]; then
            cp -r "$dep" "$PROJECT_DIR/spire/"
        fi
    done

    # 复制 mariadb 驱动进构建上下文（cjpm.toml 用 ${MARIADB_PATH} 引用）
    echo "=== 复制 mariadb 驱动 ==="
    MARIADB_SRC="${MARIADB_PATH:-/Users/yaojiwww/Developer/mysql-driver}"
    rm -rf "$PROJECT_DIR/mariadb_driver"
    cp -r "$MARIADB_SRC" "$PROJECT_DIR/mariadb_driver"

    # 修补兼容性问题: HttpResponse.cj 需显式导入 DataModel 才能使用 toJson 扩展
    echo "=== 应用兼容性补丁 ==="
    sed -i '' 's/import stdx.serialization.serialization.Serializable/import stdx.serialization.serialization.{Serializable, DataModel}/' \
        "$PROJECT_DIR/spire/soulsoft_web_http/src/HttpResponse.cj" 2>/dev/null || \
    sed -i 's/import stdx.serialization.serialization.Serializable/import stdx.serialization.serialization.{Serializable, DataModel}/' \
        "$PROJECT_DIR/spire/soulsoft_web_http/src/HttpResponse.cj"

    echo "=== 构建 Docker 镜像 ==="
    docker build -t "$IMAGE_NAME" "$PROJECT_DIR"

    echo "=== 在容器中编译 ==="
    docker run --rm -v "$PROJECT_DIR/output:/app/target" \
        "$IMAGE_NAME" \
        sh -c "cjpm build && cp -r target/* /app/target/ 2>/dev/null || true"

    echo "=== 构建完成 ==="
    ls -la "$PROJECT_DIR/output/" 2>/dev/null || echo "请检查容器内构建结果"
}

run() {
    if [ ! -f "$PROJECT_DIR/output/release/bin/main" ]; then
        echo "未找到构建产物，请先运行: $0 build"
        exit 1
    fi
    if docker ps --format '{{.Names}}' | grep -q "^${CONTAINER_NAME}$"; then
        echo "服务已在运行，先停止旧实例..."
        docker rm -f "$CONTAINER_NAME" >/dev/null
    fi
    echo "=== 启动服务 http://localhost:${PORT} ==="
    echo "按 Ctrl+C 停止"
    echo ""
    exec docker run --rm --name "$CONTAINER_NAME" -p "${PORT}:${PORT}" \
        -v "$PROJECT_DIR/output:/app/output" \
        --entrypoint="" \
        -e CANGJIE_RUNNING_IN_CONTAINER=true \
        -e PHARMACY_DB_HOST=host.docker.internal \
        -e PHARMACY_DB_USER="${PHARMACY_DB_USER:-pharmacy_app}" \
        -e PHARMACY_DB_PASSWORD="${PHARMACY_DB_PASSWORD}" \
        -e PHARMACY_DB_NAME="${PHARMACY_DB_NAME:-pharmacy}" \
        -e PHARMACY_JWT_SECRET="${PHARMACY_JWT_SECRET}" \
        -e PHARMACY_REDIS_HOST=host.docker.internal \
        -e PHARMACY_REDIS_PORT=6379 \
        "$IMAGE_NAME" \
        sh -c "export LD_LIBRARY_PATH=/opt/cangjie/runtime/lib/linux_aarch64_cjnative:/opt/cangjie/tools/lib:/opt/stdx/linux_aarch64_cjnative/dynamic/stdx; /app/output/release/bin/main"
}

stop() {
    if docker ps --format '{{.Names}}' | grep -q "^${CONTAINER_NAME}$"; then
        docker rm -f "$CONTAINER_NAME"
        echo "服务已停止"
    else
        echo "服务未在运行"
    fi
}

case "$MODE" in
    build) build ;;
    run)   run ;;
    stop)  stop ;;
    *)
        echo "用法: $0 [build|run|stop]"
        echo "  build  编译项目(默认)"
        echo "  run    启动服务 (PORT 环境变量可改端口，默认 8080)"
        echo "  stop   停止服务"
        exit 1
        ;;
esac
