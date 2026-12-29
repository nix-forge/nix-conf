use super::*;
/// Credentials for the desktop, read and written with the `nix-seal` command.
/// It needs the administrator key, so run this on an administrator machine.
pub struct Sealed {
    directory: Option<String>,
}
impl Sealed {
    pub fn open(a: &Args) -> Self {
        Self {
            directory: a
                .has("secrets-dir")
                .then(|| a.get("secrets-dir", "").to_owned()),
        }
    }
    async fn nix_seal(&self, arguments: &[&str], input: Option<&str>) -> Result<String> {
        let mut all = vec!["nix-seal"];
        if let Some(directory) = &self.directory {
            all.extend(["--dir", directory]);
        }
        all.extend(arguments);
        command(&all, input).await
    }
    pub async fn existing(&self, name: &str) -> Result<Option<String>> {
        let listing = self.nix_seal(&["list"], None).await?;
        let known = listing
            .lines()
            .take_while(|line| !line.starts_with("Targets"))
            .any(|line| line.split_whitespace().next() == Some(name));
        if !known {
            return Ok(None);
        }
        Ok(Some(self.nix_seal(&["show", name], None).await?))
    }
    pub async fn seal(&self, name: &str, value: &str) -> Result<()> {
        let state = match self.existing(name).await? {
            Some(sealed) if sealed == value => "Verified",
            Some(_) => return fail("the sealed credential differs"),
            None => {
                self.nix_seal(&["set", name, "--to", "desktop"], Some(value))
                    .await?;
                "Created"
            }
        };
        println!("{state} sealed credential");
        Ok(())
    }
}
