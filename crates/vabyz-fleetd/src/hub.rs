//! Hub (serveur du parc) : assemble l'état de toutes les machines.
//!
//! Sources : la liste des machines de `fleet.nix` (configuration), Headscale
//! (`headscale nodes list -o json` : présence dans le VPN, connexion) et l'agent de
//! chaque machine (`GET /v1/machine`, interrogés en parallèle).

use std::collections::HashMap;
use std::process::Command;
use std::thread;
use std::time::Duration;

use serde_json::Value;
use vabyz_core::fleet::{API_VERSION, Config, FleetStatus, MachineReport, MachineState};

/// Une machine telle que la voit Headscale.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct VpnNode {
    pub online: bool,
    pub ip: Option<String>,
    pub last_seen: Option<String>,
}

/// Lit la sortie JSON de `headscale nodes list -o json`, indexée par nom de machine
/// (`given_name`, choisi par `tailscale up --hostname`).
pub fn parse_nodes(json: &str) -> HashMap<String, VpnNode> {
    let Ok(Value::Array(nodes)) = serde_json::from_str::<Value>(json) else {
        return HashMap::new();
    };
    nodes
        .iter()
        .filter_map(|n| {
            let name = n
                .get("given_name")
                .or_else(|| n.get("name"))
                .and_then(Value::as_str)?
                .to_string();
            let ip = n
                .get("ip_addresses")
                .and_then(Value::as_array)
                .and_then(|ips| {
                    ips.iter()
                        .filter_map(Value::as_str)
                        .find(|ip| !ip.contains(':'))
                })
                .map(str::to_string);
            let last_seen = match n.get("last_seen") {
                Some(Value::String(s)) => Some(s.clone()),
                Some(Value::Object(o)) => o.get("seconds").map(|s| match s {
                    Value::String(s) => s.clone(),
                    other => other.to_string(),
                }),
                _ => None,
            };
            let online = n.get("online").and_then(Value::as_bool).unwrap_or(false);
            Some((
                name,
                VpnNode {
                    online,
                    ip,
                    last_seen,
                },
            ))
        })
        .collect()
}

fn headscale_nodes(config: &Config) -> HashMap<String, VpnNode> {
    let Some(cmd) = &config.headscale else {
        return HashMap::new();
    };
    match Command::new(cmd)
        .args(["nodes", "list", "-o", "json"])
        .output()
    {
        Ok(out) if out.status.success() => parse_nodes(&String::from_utf8_lossy(&out.stdout)),
        Ok(out) => {
            eprintln!(
                "headscale : {}",
                String::from_utf8_lossy(&out.stderr).trim()
            );
            HashMap::new()
        }
        Err(e) => {
            eprintln!("headscale : {e}");
            HashMap::new()
        }
    }
}

fn fetch_machine(config: &Config, name: &str) -> Result<MachineState, String> {
    let agent = ureq::Agent::config_builder()
        .timeout_global(Some(Duration::from_secs(3)))
        .build()
        .new_agent();
    let url = format!("{}/v1/machine", config.url_of(name));
    agent
        .get(&url)
        .call()
        .map_err(|e| e.to_string())?
        .body_mut()
        .read_json::<MachineState>()
        .map_err(|e| e.to_string())
}

/// Rapport complet du parc. `local` : état de la machine du hub (lu sans passer par le réseau).
pub fn fleet_status(config: &Config, local: MachineState) -> FleetStatus {
    let nodes = headscale_nodes(config);

    // Les machines de fleet.nix, puis celles du VPN qui n'y sont pas (installées à la main)
    let mut names = config.machines.clone();
    let mut extra: Vec<_> = nodes
        .keys()
        .filter(|n| !names.contains(n))
        .cloned()
        .collect();
    extra.sort();
    names.extend(extra);

    let states: Vec<Result<MachineState, String>> = thread::scope(|scope| {
        let handles: Vec<_> = names
            .iter()
            .map(|name| {
                let local = local.clone();
                let node = nodes.get(name);
                // Sans réponse de Headscale (nodes vide), on interroge quand même tout le monde.
                // On ne se fie pas à son champ « online » : Headscale 0.29 le renvoie à false
                // pour des machines bien connectées. Seul l'agent fait foi.
                let skip = (!nodes.is_empty() && node.is_none()).then_some("pas dans le VPN");
                scope.spawn(move || {
                    if *name == config.name {
                        Ok(local)
                    } else if let Some(reason) = skip {
                        Err(reason.to_string())
                    } else {
                        fetch_machine(config, name)
                    }
                })
            })
            .collect();
        handles
            .into_iter()
            .map(|h| h.join().unwrap_or_else(|_| Err("erreur interne".into())))
            .collect()
    });

    let machines = names
        .into_iter()
        .zip(states)
        .map(|(name, state)| {
            let node = nodes.get(&name);
            let (state, error) = match state {
                Ok(s) => (Some(s), None),
                Err(e) => (None, Some(e)),
            };
            MachineReport {
                in_vpn: node.is_some(),
                // En ligne : l'agent a répondu, ou Headscale la voit connectée
                online: state.is_some() || node.is_some_and(|n| n.online),
                vpn_ip: node.and_then(|n| n.ip.clone()),
                last_seen: node.and_then(|n| n.last_seen.clone()),
                state,
                error,
                name,
            }
        })
        .collect();

    FleetStatus {
        api_version: API_VERSION,
        hub: config.name.clone(),
        machines,
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn lit_les_machines_de_headscale() {
        let json = r#"[
          {"id": "1", "name": "server", "given_name": "server", "online": true,
           "ip_addresses": ["fd7a:115c:a1e0::1", "100.64.0.1"],
           "last_seen": {"seconds": "1766100000", "nanos": 0}},
          {"id": "3", "name": "chromebook-x", "given_name": "chromebook", "online": false,
           "ip_addresses": ["100.64.0.3"], "last_seen": "2026-12-18T10:00:00Z"}
        ]"#;
        let nodes = parse_nodes(json);
        assert_eq!(nodes.len(), 2);
        let server = &nodes["server"];
        assert!(server.online);
        assert_eq!(server.ip.as_deref(), Some("100.64.0.1"));
        assert_eq!(server.last_seen.as_deref(), Some("1766100000"));
        let cb = &nodes["chromebook"];
        assert!(!cb.online);
        assert_eq!(cb.last_seen.as_deref(), Some("2026-12-18T10:00:00Z"));
    }

    #[test]
    fn sortie_illisible() {
        assert!(parse_nodes("pas du json").is_empty());
        assert!(parse_nodes("{}").is_empty());
    }
}
