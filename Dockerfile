FROM ubuntu:22.04

# 避免交互式安装提示
ENV DEBIAN_FRONTEND=noninteractive

# 安装编译依赖（apt 源换清华镜像，避免官方源 502/龟速）
RUN sed -i 's|http://ports.ubuntu.com|http://mirrors.tuna.tsinghua.edu.cn|g' /etc/apt/sources.list \
    && apt-get update && apt-get install -y \
    gcc g++ make unzip libssl-dev git \
    && rm -rf /var/lib/apt/lists/*

# 安装 Cangjie SDK
COPY docker/cangjie-sdk-linux-aarch64-1.1.3.tar.gz /tmp/
RUN tar -xzf /tmp/cangjie-sdk-linux-aarch64-1.1.3.tar.gz -C /opt/ \
    && rm /tmp/cangjie-sdk-linux-aarch64-1.1.3.tar.gz

ENV CANGJIE_HOME=/opt/cangjie
ENV PATH="${CANGJIE_HOME}/bin:${CANGJIE_HOME}/tools/bin:${PATH}"
ENV LD_LIBRARY_PATH="${CANGJIE_HOME}/runtime/lib/linux_aarch64_cjnative:${CANGJIE_HOME}/tools/lib"

# 安装 stdx
COPY docker/cangjie-stdx-linux-aarch64-1.1.3.1.zip /tmp/
RUN unzip -q /tmp/cangjie-stdx-linux-aarch64-1.1.3.1.zip -d /opt/stdx \
    && rm /tmp/cangjie-stdx-linux-aarch64-1.1.3.1.zip

ENV CANGJIE_STDX_PATH=/opt/stdx/linux_aarch64_cjnative/dynamic/stdx

# 复制依赖库（天擎框架）
COPY spire/ /opt/spire/
ENV SPIRE_PATH=/opt/spire/

# 复制 mariadb 驱动
COPY mariadb_driver/ /opt/mariadb/
ENV MARIADB_PATH=/opt/mariadb

# 复制项目源码
WORKDIR /app
COPY src/ /app/src/
COPY cjpm.toml /app/cjpm.toml

# 构建
CMD ["cjpm", "build"]
