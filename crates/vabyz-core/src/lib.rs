//! Types partagés de vabyzOS.
//!
//! Ils décrivent une machine du parc telle que la déclare `hosts/<nom>/settings.nix`.
//! Ce fichier se lit en JSON avec :
//!
//! ```sh
//! nix eval --json --file hosts/workstation/settings.nix
//! ```
//!
//! Les daemons (`vabyz-sysd`, `vabyz-fleetd`), l'installateur et les applications
//! partagent ces types pour parler de la même machine.

use serde::{Deserialize, Serialize};
use std::fmt;

pub mod fleet;

/// Rôle d'une machine. Miroir de l'option NixOS `vabyz.roles`.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash, Serialize, Deserialize)]
#[serde(rename_all = "lowercase")]
pub enum Role {
    /// Poste graphique.
    Desktop,
    /// Machine à batterie (suppose `Desktop`).
    Laptop,
    /// Machine sans écran administrée à distance.
    Server,
    /// Serveur central du parc (suppose `Server`).
    Homelab,
}

impl Role {
    /// Rôle que celui-ci suppose, s'il y en a un.
    pub fn requires(self) -> Option<Role> {
        match self {
            Role::Laptop => Some(Role::Desktop),
            Role::Homelab => Some(Role::Server),
            Role::Desktop | Role::Server => None,
        }
    }
}

impl fmt::Display for Role {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.write_str(match self {
            Role::Desktop => "desktop",
            Role::Laptop => "laptop",
            Role::Server => "server",
            Role::Homelab => "homelab",
        })
    }
}

/// Fabricant du processeur. Miroir de `vabyz.hardware.cpu`.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Default, Serialize, Deserialize)]
#[serde(rename_all = "lowercase")]
pub enum Cpu {
    Amd,
    Intel,
    #[default]
    Other,
}

/// Carte graphique principale. Miroir de `vabyz.hardware.gpu`.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Default, Serialize, Deserialize)]
#[serde(rename_all = "lowercase")]
pub enum Gpu {
    Nvidia,
    Amd,
    Intel,
    #[default]
    None,
}

/// Source du mot de passe de l'utilisateur principal.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Default, Serialize, Deserialize)]
#[serde(rename_all = "lowercase")]
pub enum PasswordMode {
    /// Hash chiffré dans `secrets/secrets.yaml`, commun à tout le parc.
    #[default]
    Sops,
    /// Hash propre à la machine, hors du dépôt.
    Local,
}

/// Contenu de `hosts/<nom>/settings.nix`.
///
/// Les champs absents prennent les valeurs de `defaultSettings` (lib/default.nix).
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase", default)]
pub struct HostSettings {
    pub host_name: Option<String>,
    pub username: String,
    pub git_username: String,
    pub git_email: String,
    pub locale: String,
    pub timezone: String,
    pub keyboard_layout: String,
    pub keyboard_options: String,
    pub password_mode: PasswordMode,
    pub roles: Vec<Role>,
    pub cpu: Cpu,
    pub gpu: Gpu,
    pub features: Vec<String>,
    pub home_modules: Vec<String>,
}

impl Default for HostSettings {
    fn default() -> Self {
        Self {
            host_name: None,
            username: "vabyz971".into(),
            git_username: "vabyz971".into(),
            git_email: String::new(),
            locale: "fr_FR.UTF-8".into(),
            timezone: "America/Toronto".into(),
            keyboard_layout: "fr,us".into(),
            keyboard_options: "grp:alt_shift_toggle".into(),
            password_mode: PasswordMode::Sops,
            roles: Vec::new(),
            cpu: Cpu::Other,
            gpu: Gpu::None,
            features: Vec::new(),
            home_modules: Vec::new(),
        }
    }
}

/// Incohérence dans les réglages d'une machine.
#[derive(Debug, Clone, PartialEq, Eq, thiserror::Error)]
pub enum SettingsError {
    #[error("le rôle {role} demande aussi le rôle {requires}")]
    MissingRole { role: Role, requires: Role },
    #[error("aucun rôle déclaré")]
    NoRole,
}

impl HostSettings {
    /// Lit le JSON produit par `nix eval --json --file hosts/<nom>/settings.nix`.
    pub fn from_json(json: &str) -> serde_json::Result<Self> {
        serde_json::from_str(json)
    }

    pub fn has_role(&self, role: Role) -> bool {
        self.roles.contains(&role)
    }

    /// Vérifie les mêmes règles que les assertions NixOS de `modules/options.nix`.
    pub fn validate(&self) -> Result<(), SettingsError> {
        if self.roles.is_empty() {
            return Err(SettingsError::NoRole);
        }
        for &role in &self.roles {
            if let Some(requires) = role.requires()
                && !self.has_role(requires)
            {
                return Err(SettingsError::MissingRole { role, requires });
            }
        }
        Ok(())
    }

    /// Rôles proposés pour un matériel détecté, comme le fera `vabyz-fleetd` :
    /// batterie → laptop, écran → desktop, sinon server.
    pub fn suggest_roles(has_battery: bool, has_display: bool) -> Vec<Role> {
        match (has_battery, has_display) {
            (true, _) => vec![Role::Desktop, Role::Laptop],
            (false, true) => vec![Role::Desktop],
            (false, false) => vec![Role::Server],
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    // Équivalent JSON de hosts/laptop/settings.nix
    const LAPTOP: &str = r#"{
        "hostName": "laptop-vabyz",
        "username": "vabyz971",
        "roles": ["desktop", "laptop"],
        "cpu": "amd",
        "gpu": "nvidia",
        "features": ["nautilus", "blip"],
        "homeModules": ["niri", "noctalia", "nautilus"]
    }"#;

    #[test]
    fn lit_un_settings_nix() {
        let s = HostSettings::from_json(LAPTOP).unwrap();
        assert_eq!(s.host_name.as_deref(), Some("laptop-vabyz"));
        assert_eq!(s.roles, vec![Role::Desktop, Role::Laptop]);
        assert_eq!(s.cpu, Cpu::Amd);
        assert_eq!(s.gpu, Gpu::Nvidia);
        // Champ absent : valeur par défaut
        assert_eq!(s.locale, "fr_FR.UTF-8");
        assert!(s.validate().is_ok());
    }

    #[test]
    fn laptop_sans_desktop_est_refuse() {
        let s = HostSettings {
            roles: vec![Role::Laptop],
            ..Default::default()
        };
        assert_eq!(
            s.validate(),
            Err(SettingsError::MissingRole {
                role: Role::Laptop,
                requires: Role::Desktop
            })
        );
    }

    #[test]
    fn role_inconnu_est_une_erreur() {
        assert!(HostSettings::from_json(r#"{"roles": ["mobile"]}"#).is_err());
    }

    #[test]
    fn suggestion_de_roles() {
        assert_eq!(
            HostSettings::suggest_roles(false, false),
            vec![Role::Server]
        );
        assert_eq!(
            HostSettings::suggest_roles(true, true),
            vec![Role::Desktop, Role::Laptop]
        );
    }
}
