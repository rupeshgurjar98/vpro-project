#!/bin/bash
exec > >(tee /var/log/user-data.log|logger -t user-data -s 2>/dev/console) 2>&1

# 1. System Limits & Kernel Parameters (Elasticsearch ke liye zaroori)
cp /etc/sysctl.conf /root/sysctl.conf_backup
cat <<EOT >> /etc/sysctl.conf
vm.max_map_count=262144
fs.file-max=65536
EOT
sysctl -p

cp /etc/security/limits.conf /root/sec_limit.conf_backup
cat <<EOT >> /etc/security/limits.conf
sonarqube   -   nofile   65536
sonarqube   -   nproc    4096
EOT

# 2. Install Java 21, PostgreSQL (Ubuntu Default Repo), Nginx & Tools
apt-get update -y
apt-get install -y openjdk-21-jdk postgresql postgresql-contrib nginx wget curl unzip net-tools

# 3. Configure PostgreSQL Database & User
systemctl enable postgresql.service
systemctl start postgresql.service

sudo -u postgres psql -c "CREATE USER sonar WITH ENCRYPTED PASSWORD 'admin123';"
sudo -u postgres psql -c "CREATE DATABASE sonarqube OWNER sonar;"
sudo -u postgres psql -c "GRANT ALL PRIVILEGES ON DATABASE sonarqube TO sonar;"
systemctl restart postgresql.service

# 4. Download & Extract Latest SonarQube (26.12.0.136340)
SONAR_VERSION="26.12.0.136340"
cd /tmp
wget -q https://sonarsource.com{SONAR_VERSION}.zip
unzip -o sonarqube-${SONAR_VERSION}.zip -d /opt/
rm -rf /opt/sonarqube
mv /opt/sonarqube-${SONAR_VERSION} /opt/sonarqube
rm -f /tmp/sonarqube-${SONAR_VERSION}.zip

# 5. Create Sonar User & Set Permissions
groupadd -f sonar
id -u sonar &>/dev/null || useradd -c "SonarQube - User" -d /opt/sonarqube/ -g sonar sonar
chown -R sonar:sonar /opt/sonarqube/
chmod +x /opt/sonarqube/bin/linux-x86-64/sonar.sh

# 6. Configure sonar.properties
cp /opt/sonarqube/conf/sonar.properties /root/sonar.properties_backup
cat <<EOT > /opt/sonarqube/conf/sonar.properties
sonar.jdbc.username=sonar
sonar.jdbc.password=admin123
sonar.jdbc.url=jdbc:postgresql://localhost/sonarqube
sonar.web.host=0.0.0.0
sonar.web.port=9000
sonar.search.javaOpts=-Xmx512m -Xms512m -XX:+HeapDumpOnOutOfMemoryError
sonar.log.level=INFO
sonar.path.logs=logs
EOT

# 7. Create Systemd Service with Java 21
cat <<EOT > /etc/systemd/system/sonarqube.service
[Unit]
Description=SonarQube service
After=syslog.target network.target postgresql.service

[Service]
Type=forking
Environment="JAVA_HOME=/usr/lib/jvm/java-21-openjdk-amd64"
ExecStart=/opt/sonarqube/bin/linux-x86-64/sonar.sh start
ExecStop=/opt/sonarqube/bin/linux-x86-64/sonar.sh stop
User=sonar
Group=sonar
Restart=always
LimitNOFILE=65536
LimitNPROC=4096

[Install]
WantedBy=multi-user.target
EOT

systemctl daemon-reload
systemctl enable sonarqube.service
systemctl start sonarqube.service

# 8. Configure Nginx Reverse Proxy (Port 80 -> 9000)
rm -rf /etc/nginx/sites-enabled/default
rm -rf /etc/nginx/sites-available/default

cat <<EOT > /etc/nginx/sites-available/sonarqube
server {
    listen      80;
    server_name _;

    access_log  /var/log/nginx/sonar.access.log;
    error_log   /var/log/nginx/sonar.error.log;

    proxy_buffers 16 64k;
    proxy_buffer_size 128k;

    location / {
        proxy_pass  http://127.0.0.1:9000;
        proxy_next_upstream error timeout invalid_header http_500 http_502 http_503 http_504;
        proxy_redirect off;

        proxy_set_header    Host            \$host;
        proxy_set_header    X-Real-IP       \$remote_addr;
        proxy_set_header    X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header    X-Forwarded-Proto http;
    }
}
EOT

ln -sf /etc/nginx/sites-available/sonarqube /etc/nginx/sites-enabled/sonarqube
systemctl enable nginx.service
systemctl restart nginx.service

# 9. Firewall Rules (If UFW is enabled)
ufw allow 80,9000/tcp || true

echo "SonarQube Installation Completed Successfully!"

