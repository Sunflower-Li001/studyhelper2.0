# 智学陪伴 - 华为云同步服务端

## 部署方式

### 方式一：华为云 ECS（推荐）

1. 购买华为云 ECS（2核 4GB，Ubuntu 22.04，弹性公网IP）
2. 安装 Node.js >= 18：
   ```bash
   curl -fsSL https://deb.nodesource.com/setup_20.x | sudo bash -
   sudo apt-get install -y nodejs
   ```
3. 上传代码：
   ```bash
   scp -r cloud-server ubuntu@<公网IP>:~/
   ```
4. 启动服务（建议使用 pm2 守护）：
   ```bash
   cd ~/cloud-server
   npm install
   node server.js
   ```
5. 安全组放行 TCP 8081 端口

### 方式二：本地运行（用于开发调试）

```bash
cd cloud-server
node server.js
```

## API 文档

### 健康检查
```
GET /api/status
```

### 保存森林快照
```
POST /api/save/:deviceId
Content-Type: application/json

{ ... ForestSnapshot JSON ... }
```

### 读取森林快照
```
GET /api/load/:deviceId
```

## HarmonyOS 客户端配置

在根目录 `README.md` 所述的 `entry/src/main/ets/service/LocalDeploymentConfig.ets` 中设置 `CLOUD_HOST`。该本地配置文件不应提交。

