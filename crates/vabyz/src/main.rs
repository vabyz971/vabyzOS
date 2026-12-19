//! `vabyz` : CLI de vabyzOS.
//!
//! ```text
//! vabyz status          état du parc (tableau)
//! vabyz status --json   même chose en JSON
//! vabyz status --hub http://server.vabyz:7070
//! ```

use std::io::IsTerminal;
use std::process::ExitCode;
use std::time::Duration;

use vabyz_core::fleet::{CONFIG_PATH, Config, FleetStatus, Health, MachineReport};

const USAGE: &str = "\
Utilisation : vabyz <commande>

Commandes :
  status [--json] [--hub URL]   État des machines du parc (VPN, génération NixOS, déploiement)
  help                          Affiche cette aide";

fn main() -> ExitCode {
    let args: Vec<String> = std::env::args().skip(1).collect();
    match args.first().map(String::as_str) {
        Some("status") => status(&args[1..]),
        Some("help" | "-h" | "--help") | None => {
            println!("{USAGE}");
            ExitCode::SUCCESS
        }
        Some(other) => {
            eprintln!("vabyz : commande inconnue « {other} »\n\n{USAGE}");
            ExitCode::FAILURE
        }
    }
}

fn status(args: &[String]) -> ExitCode {
    let mut json = false;
    let mut hub = None;
    let mut it = args.iter();
    while let Some(a) = it.next() {
        match a.as_str() {
            "--json" => json = true,
            "--hub" => hub = it.next().cloned(),
            other => {
                eprintln!("vabyz status : option inconnue « {other} »");
                return ExitCode::FAILURE;
            }
        }
    }

    let hub = match hub.map(Ok).unwrap_or_else(hub_from_config) {
        Ok(h) => h,
        Err(e) => {
            eprintln!("vabyz : {e}");
            return ExitCode::FAILURE;
        }
    };

    let agent = ureq::Agent::config_builder()
        .timeout_global(Some(Duration::from_secs(15)))
        .build()
        .new_agent();
    let url = format!("{}/v1/fleet", hub.trim_end_matches('/'));
    let fleet: FleetStatus = match agent
        .get(&url)
        .call()
        .and_then(|mut r| r.body_mut().read_json())
    {
        Ok(f) => f,
        Err(e) => {
            eprintln!("vabyz : le serveur du parc ne répond pas ({url}) : {e}");
            eprintln!("Cette machine est-elle dans le VPN ? (tailscale status)");
            return ExitCode::FAILURE;
        }
    };

    if json {
        println!(
            "{}",
            serde_json::to_string_pretty(&fleet).unwrap_or_default()
        );
    } else {
        print!("{}", render(&fleet, std::io::stdout().is_terminal()));
    }
    ExitCode::SUCCESS
}

fn hub_from_config() -> Result<String, String> {
    let text = std::fs::read_to_string(CONFIG_PATH).map_err(|e| {
        format!("{CONFIG_PATH} illisible ({e}) : précise le serveur avec --hub URL")
    })?;
    let config: Config = serde_json::from_str(&text).map_err(|e| format!("{CONFIG_PATH} : {e}"))?;
    Ok(config.hub_url())
}

/// Durée lisible : 3 j, 5 h, 12 min.
fn duration(secs: u64) -> String {
    match secs {
        s if s >= 86_400 => format!("{} j", s / 86_400),
        s if s >= 3_600 => format!("{} h", s / 3_600),
        s => format!("{} min", s / 60),
    }
}

fn health_label(m: &MachineReport, color: bool) -> String {
    let (text, code) = match m.health() {
        Health::Ok => ("● ok", "32"),
        Health::Warning => ("● attention", "33"),
        Health::Offline if m.in_vpn => ("○ éteinte", "90"),
        Health::Offline => ("○ hors VPN", "90"),
    };
    if color {
        format!("\x1b[{code}m{text}\x1b[0m")
    } else {
        text.to_string()
    }
}

/// Détail de ce qui ne va pas, pour la colonne « Remarque ».
fn remark(m: &MachineReport) -> String {
    let mut notes = Vec::new();
    match &m.state {
        Some(s) => {
            if s.reboot_required {
                notes.push("redémarrage à faire".to_string());
            }
            if let Some(c) = &s.comin {
                for (failed, what) in [
                    (c.fetch_failed, "récupération"),
                    (c.eval_failed, "évaluation"),
                    (c.build_failed, "construction"),
                    (c.deployment_failed, "déploiement"),
                ] {
                    if failed {
                        notes.push(format!("{what} échouée"));
                    }
                }
                if c.reboot_required && !s.reboot_required {
                    notes.push("redémarrage demandé par Comin".to_string());
                }
            }
        }
        None if !m.in_vpn => notes.push("pas dans le VPN".to_string()),
        None if m.online => notes.push("vabyz-fleetd ne répond pas".to_string()),
        None => {}
    }
    notes.join(", ")
}

/// Tableau aligné. Les largeurs ignorent les codes couleur.
fn render(fleet: &FleetStatus, color: bool) -> String {
    let header = [
        "MACHINE", "ÉTAT", "VPN", "NIXOS", "GÉN.", "COMMIT", "ALLUMÉE", "REMARQUE",
    ];
    let rows: Vec<[String; 8]> = fleet
        .machines
        .iter()
        .map(|m| {
            let s = m.state.as_ref();
            [
                m.name.clone(),
                health_label(m, false),
                m.vpn_ip.clone().unwrap_or_else(|| "-".into()),
                s.and_then(|s| s.nixos_version.as_deref())
                    .map(|v| v.split('.').take(2).collect::<Vec<_>>().join("."))
                    .unwrap_or_else(|| "-".into()),
                s.and_then(|s| {
                    let g = s.generation?;
                    Some(match s.profile.as_deref() {
                        Some("system") | None => g.to_string(),
                        Some(p) => format!("{g} ({p})"),
                    })
                })
                .unwrap_or_else(|| "-".into()),
                s.and_then(|s| s.comin.as_ref())
                    .and_then(|c| c.short_commit().map(str::to_string))
                    .unwrap_or_else(|| "-".into()),
                s.and_then(|s| s.uptime_secs)
                    .map(duration)
                    .unwrap_or_else(|| "-".into()),
                remark(m),
            ]
        })
        .collect();

    let mut widths = header.map(|h| h.chars().count());
    for row in &rows {
        for (w, cell) in widths.iter_mut().zip(row) {
            *w = (*w).max(cell.chars().count());
        }
    }

    let mut out = String::new();
    let line = |cells: &[String], out: &mut String, colored: Option<String>| {
        let mut parts = Vec::new();
        for (i, (cell, w)) in cells.iter().zip(widths).enumerate() {
            let pad = " ".repeat(w - cell.chars().count());
            let text = match (&colored, i) {
                (Some(c), 1) => c.clone(),
                _ => cell.clone(),
            };
            parts.push(format!("{text}{pad}"));
        }
        out.push_str(parts.join("  ").trim_end());
        out.push('\n');
    };
    let head: Vec<String> = header.iter().map(|h| h.to_string()).collect();
    line(&head, &mut out, None);
    for (m, row) in fleet.machines.iter().zip(&rows) {
        let colored = color.then(|| health_label(m, true));
        line(row, &mut out, colored);
    }
    let ok = fleet
        .machines
        .iter()
        .filter(|m| m.health() == Health::Ok)
        .count();
    out.push_str(&format!(
        "\n{ok}/{} machines à jour · rapport de {}\n",
        fleet.machines.len(),
        fleet.hub
    ));
    out
}

#[cfg(test)]
mod tests {
    use super::*;
    use vabyz_core::fleet::{API_VERSION, CominState, MachineState};

    fn fleet() -> FleetStatus {
        FleetStatus {
            api_version: API_VERSION,
            hub: "server".into(),
            machines: vec![
                MachineReport {
                    name: "server".into(),
                    in_vpn: true,
                    online: true,
                    vpn_ip: Some("100.64.0.1".into()),
                    last_seen: None,
                    state: Some(MachineState {
                        name: "server".into(),
                        hostname: "server-vabyz".into(),
                        nixos_version: Some("26.05.20261105.c56a87d".into()),
                        generation: Some(12),
                        profile: Some("comin".into()),
                        reboot_required: false,
                        uptime_secs: Some(3 * 86_400),
                        comin: Some(CominState {
                            commit: Some("5fe1405af22082cd86694e3f530471301b5e1978".into()),
                            status: Some("done".into()),
                            ..Default::default()
                        }),
                    }),
                    error: None,
                },
                MachineReport {
                    name: "laptop".into(),
                    in_vpn: false,
                    online: false,
                    vpn_ip: None,
                    last_seen: None,
                    state: None,
                    error: Some("injoignable".into()),
                },
            ],
        }
    }

    #[test]
    fn tableau() {
        let out = render(&fleet(), false);
        let lines: Vec<&str> = out.lines().collect();
        assert!(lines[0].starts_with("MACHINE"));
        assert!(lines[1].starts_with("server"));
        assert!(lines[1].contains("● ok"));
        assert!(lines[1].contains("26.05"));
        assert!(lines[1].contains("5fe1405"));
        assert!(lines[1].contains("12 (comin)"));
        assert!(lines[1].contains("3 j"));
        assert!(lines[2].contains("○ hors VPN"));
        assert!(lines[2].contains("pas dans le VPN"));
        assert!(out.contains("1/2 machines à jour"));
        // Colonnes alignées : « ÉTAT » commence au même endroit sur chaque ligne
        let col = |l: &str| l.chars().position(|c| c == '●' || c == '○' || c == 'É');
        assert_eq!(col(lines[0]), col(lines[1]));
        assert_eq!(col(lines[1]), col(lines[2]));
    }

    #[test]
    fn durees() {
        assert_eq!(duration(90), "1 min");
        assert_eq!(duration(7_200), "2 h");
        assert_eq!(duration(200_000), "2 j");
    }
}
