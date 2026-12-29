# Public SSH keys of this site, grouped by the machine which holds the private
# half. The other machines authorize or pin them from here.
{
  desktop = {
    login = ./desktop/login.pub;
    gitSigning = ./desktop/git-signing.pub;
    hostMlDsa = ./desktop/host-mldsa87.pub;
    macbookDeploy = ./desktop/macbook-deploy.pub;
    macbookDeployMlDsa = ./desktop/macbook-deploy-mldsa87.pub;
    raspberryPiAdmin = ./desktop/raspberry-pi-admin.pub;
    raspberryPiDeployMlDsa = ./desktop/raspberry-pi-deploy-mldsa87.pub;
    raspberryPiBackupMlDsa = ./desktop/raspberry-pi-backup-mldsa87.pub;
  };
  macbook = {
    login = ./macbook/login.pub;
    gitSigning = ./macbook/git-signing.pub;
    gitSigningHistorical = ./macbook/git-signing-historical.pub;
    host = ./macbook/host.pub;
    hostMlDsa = ./macbook/host-mldsa87.pub;
    desktopDeploy = ./macbook/desktop-deploy.pub;
    desktopDeployMlDsa = ./macbook/desktop-deploy-mldsa87.pub;
    raspberryPiAdmin = ./macbook/raspberry-pi-admin.pub;
  };
  raspberryPi = {
    hostMlDsa = ./raspberry-pi/host-mldsa87.pub;
  };
}
