//! État du parc échangé entre `vabyz-fleetd` (agent et hub) et la CLI `vabyz`.
//!
//! - chaque machine sert son [`MachineState`] (agent, `GET /v1/machine`) ;
//! - le serveur du parc assemble un [`FleetStatus`] (hub, `GET /v1/fleet`) à partir de
//!   la liste des machines de `fleet.nix`, de Headscale et de l'agent de chaque machine.

use serde::{Deserialize, Serialize};

/// Version du format JSON servi par `vabyz-fleetd`.
pub const API_VERSION: u32 = 1;

/// Port de `vabyz-fleetd` (agent et hub), joignable seulement par le VPN.
pub const DEFAULT_PORT: u16 = 7070;

/// Fichier de configuration écrit par NixOS (`modules/features/fleet.nix`), lu par
/// `vabyz-fleetd` et par la CLI `vabyz`.
pub const CONFIG_PATH: &str = "/etc/vabyzos/fleet.json";

/// Configuration de `vabyz-fleetd` et de la CLI.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct Config {
    /// Nom de cette machine dans le flake.
    pub name: String,
    /// Port d'écoute de l'agent (et du hub).
    pub port: u16,
    /// Domaine MagicDNS du VPN : les machines sont jointes en `<nom>.<baseDomain>`.
    pub base_domain: String,
    /// Machine qui fait tourner le hub (serveur du parc).
    pub hub_host: String,
    /// Machines du parc (`fleet.nix`).
    pub machines: Vec<String>,
    /// Adresse de l'exporteur Prometheus de Comin sur cette machine.
    pub comin_metrics: Option<String>,
    /// Commande `headscale` (seulement sur le hub).
    pub headscale: Option<String>,
}

impl Config {
    /// Cette machine est le hub.
    pub fn is_hub(&self) -> bool {
        self.name == self.hub_host
    }

    /// Adresse HTTP de `vabyz-fleetd` sur une machine du parc.
    pub fn url_of(&self, machine: &str) -> String {
        format!("http://{machine}.{}:{}", self.base_domain, self.port)
    }

    /// Adresse HTTP du hub.
    pub fn hub_url(&self) -> String {
        self.url_of(&self.hub_host)
    }
}

/// État d'une machine, lu localement par son agent.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct MachineState {
    /// Nom de la machine dans le flake (`hosts/<nom>`).
    pub name: String,
    /// Nom réseau (`networking.hostName`).
    pub hostname: String,
    /// Version de NixOS (`/run/current-system/nixos-version`).
    pub nixos_version: Option<String>,
    /// Numéro de la génération système active, dans le profil [`MachineState::profile`].
    pub generation: Option<u32>,
    /// Profil de cette génération : `system` (nixos-rebuild, nh) ou `comin` (déploiement
    /// automatique, `/nix/var/nix/profiles/system-profiles/comin`).
    #[serde(default)]
    pub profile: Option<String>,
    /// Le noyau ou l'initrd actifs diffèrent de ceux du démarrage : redémarrer pour les appliquer.
    pub reboot_required: bool,
    /// Temps écoulé depuis le démarrage, en secondes.
    pub uptime_secs: Option<u64>,
    /// État du déploiement automatique, si Comin tourne sur la machine.
    pub comin: Option<CominState>,
}

/// État de Comin, lu sur son exporteur Prometheus local.
#[derive(Debug, Clone, PartialEq, Eq, Default, Serialize, Deserialize)]
pub struct CominState {
    /// Commit du dépôt actuellement déployé.
    pub commit: Option<String>,
    /// Statut du dernier déploiement (`done`, `failed`...).
    pub status: Option<String>,
    /// La dernière récupération du dépôt a échoué.
    pub fetch_failed: bool,
    /// La dernière évaluation de la configuration a échoué.
    pub eval_failed: bool,
    /// La dernière construction a échoué.
    pub build_failed: bool,
    /// Le dernier déploiement a échoué.
    pub deployment_failed: bool,
    /// Comin demande un redémarrage.
    pub reboot_required: bool,
}

impl CominState {
    /// Lit le texte de l'exporteur Prometheus de Comin (`/metrics`).
    pub fn from_metrics(text: &str) -> Self {
        let mut state = CominState::default();
        for line in text.lines().filter(|l| !l.starts_with('#')) {
            let Some((metric, value)) = line.rsplit_once(' ') else {
                continue;
            };
            let on = value.trim() == "1";
            let name = metric.split('{').next().unwrap_or(metric);
            match name {
                "comin_deployment_info" => {
                    state.commit = label(metric, "commit_id");
                    state.status = label(metric, "status");
                }
                "comin_last_fetch_failed" => state.fetch_failed |= on,
                "comin_last_eval_failed" => state.eval_failed = on,
                "comin_last_build_failed" => state.build_failed = on,
                "comin_last_deployment_failed" => state.deployment_failed = on,
                "comin_need_to_reboot" => state.reboot_required = on,
                _ => {}
            }
        }
        state
    }

    /// Une étape du déploiement a échoué.
    pub fn failed(&self) -> bool {
        self.fetch_failed || self.eval_failed || self.build_failed || self.deployment_failed
    }

    /// Commit court (7 caractères), comme `git log --oneline`.
    pub fn short_commit(&self) -> Option<&str> {
        self.commit.as_deref().map(|c| &c[..c.len().min(7)])
    }
}

/// Valeur d'une étiquette Prometheus : `nom{a="x",b="y"}` → `label(.., "b") == Some("y")`.
fn label(metric: &str, key: &str) -> Option<String> {
    let inner = metric.split_once('{')?.1.strip_suffix('}')?;
    inner.split(',').find_map(|pair| {
        let (k, v) = pair.split_once('=')?;
        (k.trim() == key).then(|| v.trim().trim_matches('"').to_string())
    })
}

/// Une machine du parc vue par le hub.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct MachineReport {
    /// Nom de la machine dans le flake.
    pub name: String,
    /// Présente dans le VPN (Headscale la connaît).
    pub in_vpn: bool,
    /// Connectée au VPN en ce moment, selon Headscale.
    pub online: bool,
    /// Adresse IPv4 dans le VPN.
    pub vpn_ip: Option<String>,
    /// Dernière connexion connue (horodatage de Headscale).
    pub last_seen: Option<String>,
    /// Réponse de l'agent, si la machine a répondu.
    pub state: Option<MachineState>,
    /// Pourquoi l'agent n'a pas répondu.
    pub error: Option<String>,
}

/// Résumé lisible de l'état d'une machine.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "lowercase")]
pub enum Health {
    /// Joignable, déploiement à jour.
    Ok,
    /// Joignable mais le déploiement a échoué ou un redémarrage est attendu.
    Warning,
    /// Pas dans le VPN ou injoignable.
    Offline,
}

impl MachineReport {
    pub fn health(&self) -> Health {
        match &self.state {
            None => Health::Offline,
            Some(s) => {
                let comin_bad = s
                    .comin
                    .as_ref()
                    .is_some_and(|c| c.failed() || c.reboot_required);
                if s.reboot_required || comin_bad {
                    Health::Warning
                } else {
                    Health::Ok
                }
            }
        }
    }
}

/// État de tout le parc, servi par le hub.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct FleetStatus {
    pub api_version: u32,
    /// Machine qui a produit ce rapport (le serveur du parc).
    pub hub: String,
    pub machines: Vec<MachineReport>,
}

#[cfg(test)]
mod tests {
    use super::*;

    const METRICS: &str = r#"# HELP comin_deployment_info Info of the last deployment.
# TYPE comin_deployment_info gauge
comin_build_info{version=""} 1
comin_deployment_info{commit_id="5fe1405af22082cd86694e3f530471301b5e1978",status="done"} 1
comin_fetch_count{remote_name="origin",status="succeeded"} 1590
comin_is_suspended 0
comin_last_build_failed 0
comin_last_deployment_failed 0
comin_last_eval_failed 1
comin_last_fetch_failed{remote_name="origin"} 0
comin_need_to_reboot 0
"#;

    #[test]
    fn lit_les_metriques_de_comin() {
        let c = CominState::from_metrics(METRICS);
        assert_eq!(c.short_commit(), Some("5fe1405"));
        assert_eq!(c.status.as_deref(), Some("done"));
        assert!(c.eval_failed);
        assert!(!c.build_failed && !c.fetch_failed && !c.reboot_required);
        assert!(c.failed());
    }

    #[test]
    fn metriques_vides() {
        let c = CominState::from_metrics("");
        assert_eq!(c, CominState::default());
        assert!(!c.failed());
    }

    fn report(state: Option<MachineState>) -> MachineReport {
        MachineReport {
            name: "laptop".into(),
            in_vpn: true,
            online: state.is_some(),
            vpn_ip: None,
            last_seen: None,
            state,
            error: None,
        }
    }

    fn state() -> MachineState {
        MachineState {
            name: "laptop".into(),
            hostname: "laptop-vabyz".into(),
            nixos_version: Some("26.05".into()),
            generation: Some(42),
            profile: Some("system".into()),
            reboot_required: false,
            uptime_secs: Some(60),
            comin: Some(CominState::default()),
        }
    }

    #[test]
    fn sante_d_une_machine() {
        assert_eq!(report(None).health(), Health::Offline);
        assert_eq!(report(Some(state())).health(), Health::Ok);

        let mut s = state();
        s.reboot_required = true;
        assert_eq!(report(Some(s)).health(), Health::Warning);

        let mut s = state();
        s.comin = Some(CominState {
            build_failed: true,
            ..Default::default()
        });
        assert_eq!(report(Some(s)).health(), Health::Warning);
    }

    #[test]
    fn aller_retour_json() {
        let fleet = FleetStatus {
            api_version: API_VERSION,
            hub: "server".into(),
            machines: vec![report(Some(state()))],
        };
        let json = serde_json::to_string(&fleet).unwrap();
        assert_eq!(serde_json::from_str::<FleetStatus>(&json).unwrap(), fleet);
    }
}
