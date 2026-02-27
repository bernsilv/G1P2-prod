using './g1p2.bicep'

param location = 'eastus2'

param vmssName = 'vmss-P2-V3-prod'

param virtualNetworkName = 'vnet-eastus2-V3'
param PEsnName = 'PE-subnet-V3'
param websnName = 'web-eastus2-V3'
param bastsnName = 'AzureBastionSubnet'

param vnetAddrRange = '192.168.0.0/16'
param PEsnAddrRange = '192.168.1.0/26'
param websnAddrRange = '192.168.2.0/26'
param bastsnAddrRange = '192.168.3.0/26'

param LBpublicIPAddressName = 'g1p2-LB-pubip-V3'
param bastpublicIPAddressName = 'g1p2-bast-pubip-V3'

param vmNamePrefix = 'vmss-p2-vm-V3'
param nicNamePrefix = 'vmss-p2-nic-V3'


param adminUsername = 'azureuser'

param webnetworkSecurityGroupName = 'web-nsg-V3-prod'
param LBnetworkSecurityGroupName = 'LB-nsg-V3-prod'
param datanetworkSecurityGroupName = 'data-nsg-V3-prod'

param bastionHostName = 'g1p2-bastion-V3'

param lbname = 'G1P2-LB-V3'

param sharename = 'g1p2sharev3'

param sqlservername = 'g1p2-server-prod-V3'

param sqlAdminPassword = ''
param vmAdminPassword = ''

param LAname = 'LA-v3-prod'

param fsprivateEndpointName = 'pe-fileshare'

param fsprivateDnsZoneName = 'privatelink.file.core.windows.net'

param dbprivateEndpointName = 'dbPE'

param dbprivateDnsZoneName = 'privatelink.database.core.windows.net'

param userData = base64('''#cloud-config
runcmd:
  - |
    set -x
    sleep 30
    sudo apt update
    sudo apt install -y jq apache2 \
        php8.1 php8.1-dev php8.1-cli php-pear php-odbc

    curl -sSL https://packages.microsoft.com/keys/microsoft.asc | sudo tee /etc/apt/trusted.gpg.d/microsoft.asc > /dev/null

    curl -sSL https://packages.microsoft.com/config/ubuntu/$(lsb_release -rs)/prod.list | sudo tee /etc/apt/sources.list.d/mssql-release.list > /dev/null

    sudo apt update
    sudo ACCEPT_EULA=Y apt install -y msodbcsql18 unixodbc-dev

    sudo pecl install sqlsrv
    sudo pecl install pdo_sqlsrv

    sudo tee /etc/php/8.1/mods-available/sqlsrv.ini <<'EOF'
    extension=sqlsrv
    EOF

    sudo tee /etc/php/8.1/mods-available/pdo_sqlsrv.ini <<'EOF'
    extension=pdo_sqlsrv
    EOF

    sudo phpenmod -v 8.1 sqlsrv pdo_sqlsrv
    sudo a2enmod php8.1
    sudo systemctl restart apache2

    sudo tee /var/www/html/info.php <<'PHPEOF'
    <?php phpinfo(); ?>
    PHPEOF

    sudo tee /usr/local/bin/mount-azure-files.sh <<'EOF'
    #!/bin/bash
    set -e

    VAULT_NAME="g1p2-v3-prod"
    SECRET_NAME="g1p2-fileshare-secret-v3-prod"
    CRED_FILE="/etc/smbcredentials/g1p2sharev3.cred"

    mkdir -p /etc/smbcredentials

    TOKEN=$(curl -s -H "Metadata: true" \
      "http://169.254.169.254/metadata/identity/oauth2/token?api-version=2018-02-01&resource=https://vault.azure.net" \
      | jq -r .access_token)

    STORAGE_KEY=$(curl -s -H "Authorization: Bearer ${TOKEN}" \
      "https://${VAULT_NAME}.vault.azure.net/secrets/${SECRET_NAME}?api-version=7.4" \
      | jq -r .value)

    echo "username=g1p2sharev3" > ${CRED_FILE}
    echo "password=${STORAGE_KEY}" >> ${CRED_FILE}
    chmod 600 ${CRED_FILE}

    mkdir -p /mnt/css

    mount -t cifs //g1p2sharev3.file.core.windows.net/css-v3 \
      /mnt/css \
      -o credentials=${CRED_FILE},serverino,vers=3.0,dir_mode=0775,file_mode=0664
    EOF

    sudo chmod +x /usr/local/bin/mount-azure-files.sh

    sudo tee /etc/systemd/system/mount-azure-files.service <<'EOF'
    [Unit]
    Description=Azure Files Mount
    After=network-online.target
    Wants=network-online.target

    [Service]
    Type=oneshot
    ExecStart=/usr/local/bin/mount-azure-files.sh
    RemainAfterExit=true

    [Install]
    WantedBy=multi-user.target
    EOF
    
    sudo systemctl enable systemd-networkd-wait-online.service
    sudo systemctl daemon-reload
    
    sudo systemctl enable mount-azure-files.service
    sudo systemctl start mount-azure-files.service

    sleep 10

    ln -s /mnt/css /var/www/html/css
    sudo rm -rf /var/www/html/index.html

    sudo tee /var/www/html/keyvault.php <<'PHPEOF'
    <?php
    function getSecretFromKeyVault(string $secretName): string {
        $vaultName = "g1p2-v3-prod";

        $tokenUrl = "http://169.254.169.254/metadata/identity/oauth2/token"
            . "?api-version=2018-02-01&resource=https://vault.azure.net";

        $ch = curl_init($tokenUrl);
        curl_setopt($ch, CURLOPT_HTTPHEADER, ["Metadata: true"]);
        curl_setopt($ch, CURLOPT_RETURNTRANSFER, true);
        $tokenResponse = curl_exec($ch);
        curl_close($ch);

        if (!$tokenResponse) {
            throw new Exception("Failed to get access token");
        }

        $token = json_decode($tokenResponse, true)['access_token'];

        $kvUrl = "https://{$vaultName}.vault.azure.net/secrets/{$secretName}?api-version=7.4";

        $ch = curl_init($kvUrl);
        curl_setopt($ch, CURLOPT_HTTPHEADER, ["Authorization: Bearer $token"]);
        curl_setopt($ch, CURLOPT_RETURNTRANSFER, true);
        $secretResponse = curl_exec($ch);
        curl_close($ch);

        if (!$secretResponse) {
            throw new Exception("Failed to fetch secret");
        }

        $secretData = json_decode($secretResponse, true);

        if (!isset($secretData['value'])) {
            throw new Exception("No secret value returned");
        }

        return $secretData['value'];
    }
    ?>
    PHPEOF

    sudo chown www-data:www-data /var/www/html/keyvault.php
    sudo chmod 640 /var/www/html/keyvault.php

    sudo tee /var/www/html/logvisits.php <<'PHPEOF'
    <?php
    require_once 'keyvault.php';

    try {
        $dbPassword = getSecretFromKeyVault("g1p2-mysql-password-v3-prod");

        $conn = new PDO(
            "sqlsrv:server=tcp:g1p2-server-prod-V3.database.windows.net,1433;Database=G1P2-db",
            "dbuser",
            $dbPassword
        );

        $conn->setAttribute(PDO::ATTR_ERRMODE, PDO::ERRMODE_EXCEPTION);

        $sql = "INSERT INTO dbo.PageVisits (VisitTime, Page)
                VALUES (SYSDATETIME(), :page)";

        $stmt = $conn->prepare($sql);
        $stmt->execute([':page' => $_SERVER['REQUEST_URI']]);

    } catch (Exception $e) {
        error_log($e->getMessage());
    }
    ?>
    PHPEOF

    sudo tee /var/www/html/index.php <<'PHPEOF'
    <?php include 'logvisits.php'; ?>
    <!DOCTYPE html>
    <html>
    <head>
        <link rel="stylesheet" href="/css/style.css">
        <title>My Web App</title>
    </head>
    <body>
        <h1>Welcome!</h1>
        <p>Will says hi. Have a blessed day!</p>
    </body>
    </html>
    PHPEOF

    sudo systemctl restart apache2
''')
