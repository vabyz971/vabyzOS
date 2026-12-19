//! Agent : état de la machine locale, lu dans /run, /nix/var et /proc.

use std::fs;
use std::path::Path;
use std::time::Duration;

use vabyz_core::fleet::{CominState, Config, MachineState};

/// Chemins lus par l'agent (remplaçables dans les tests).
pub struct Paths<'a> {
    pub hostname: &'a Path,
    pub current_system: &'a Path,
    pub booted_system: &'a Path,
    pub system_profile: &'a Path,
    pub uptime: &'a Path,
}

impl Default for Paths<'static> {
    fn default() -> Self {
        Paths {
            hostname: Path::new("/proc/sys/kernel/hostname"),
            current_system: Path::new("/run/current-system"),
            booted_system: Path::new("/run/booted-system"),
            system_profile: Path::new("/nix/var/nix/profiles/system"),
            uptime: Path::new("/proc/uptime"),
        }
    }
}

pub fn machine_state(config: &Config, paths: &Paths) -> MachineState {
    MachineState {
        name: config.name.clone(),
        hostname: read_trimmed(paths.hostname).unwrap_or_else(|| config.name.clone()),
        nixos_version: read_trimmed(&paths.current_system.join("nixos-version")),
        generation: generation(paths.system_profile),
        reboot_required: reboot_required(paths.current_system, paths.booted_system),
        uptime_secs: uptime(paths.uptime),
        comin: config.comin_metrics.as_deref().and_then(comin),
    }
}

fn read_trimmed(path: &Path) -> Option<String> {
    let text = fs::read_to_string(path).ok()?;
    let text = text.trim();
    (!text.is_empty()).then(|| text.to_string())
}

/// `/nix/var/nix/profiles/system` → `system-42-link` → 42.
pub fn generation(profile: &Path) -> Option<u32> {
    let target = fs::read_link(profile).ok()?;
    let name = target.file_name()?.to_str()?;
    name.strip_prefix("system-")?
        .strip_suffix("-link")?
        .parse()
        .ok()
}

/// Le noyau, l'initrd ou les modules actifs ne sont pas ceux du démarrage.
pub fn reboot_required(current: &Path, booted: &Path) -> bool {
    ["kernel", "initrd", "kernel-modules"].iter().any(|part| {
        match (
            fs::canonicalize(current.join(part)),
            fs::canonicalize(booted.join(part)),
        ) {
            (Ok(a), Ok(b)) => a != b,
            _ => false,
        }
    })
}

fn uptime(path: &Path) -> Option<u64> {
    let text = fs::read_to_string(path).ok()?;
    let secs: f64 = text.split_whitespace().next()?.parse().ok()?;
    Some(secs as u64)
}

fn comin(url: &str) -> Option<CominState> {
    let agent = ureq::Agent::config_builder()
        .timeout_global(Some(Duration::from_secs(2)))
        .build()
        .new_agent();
    let text = agent
        .get(url)
        .call()
        .ok()?
        .body_mut()
        .read_to_string()
        .ok()?;
    Some(CominState::from_metrics(&text))
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::os::unix::fs::symlink;

    fn tmp(name: &str) -> std::path::PathBuf {
        let dir = std::env::temp_dir().join(format!("vabyz-fleetd-{name}-{}", std::process::id()));
        let _ = fs::remove_dir_all(&dir);
        fs::create_dir_all(&dir).unwrap();
        dir
    }

    #[test]
    fn numero_de_generation() {
        let dir = tmp("gen");
        let profile = dir.join("system");
        symlink("system-42-link", &profile).unwrap();
        assert_eq!(generation(&profile), Some(42));
        assert_eq!(generation(&dir.join("absent")), None);
    }

    #[test]
    fn redemarrage_necessaire() {
        let dir = tmp("reboot");
        for d in ["k1", "k2", "current", "booted"] {
            fs::create_dir_all(dir.join(d)).unwrap();
        }
        symlink(dir.join("k1"), dir.join("current/kernel")).unwrap();
        symlink(dir.join("k1"), dir.join("booted/kernel")).unwrap();
        assert!(!reboot_required(&dir.join("current"), &dir.join("booted")));

        fs::remove_file(dir.join("current/kernel")).unwrap();
        symlink(dir.join("k2"), dir.join("current/kernel")).unwrap();
        assert!(reboot_required(&dir.join("current"), &dir.join("booted")));
    }

    #[test]
    fn etat_complet() {
        let dir = tmp("state");
        fs::create_dir_all(dir.join("current")).unwrap();
        fs::write(
            dir.join("current/nixos-version"),
            "26.05.20261105.c56a87d\n",
        )
        .unwrap();
        fs::write(dir.join("hostname"), "laptop-vabyz\n").unwrap();
        fs::write(dir.join("uptime"), "3600.52 7000.10\n").unwrap();
        symlink("system-7-link", dir.join("system")).unwrap();
        let config = Config {
            name: "laptop".into(),
            port: 7070,
            base_domain: "vabyz".into(),
            hub_host: "server".into(),
            machines: vec![],
            comin_metrics: None,
            headscale: None,
        };
        let paths = Paths {
            hostname: &dir.join("hostname"),
            current_system: &dir.join("current"),
            booted_system: &dir.join("current"),
            system_profile: &dir.join("system"),
            uptime: &dir.join("uptime"),
        };
        let s = machine_state(&config, &paths);
        assert_eq!(s.hostname, "laptop-vabyz");
        assert_eq!(s.nixos_version.as_deref(), Some("26.05.20261105.c56a87d"));
        assert_eq!(s.generation, Some(7));
        assert_eq!(s.uptime_secs, Some(3600));
        assert!(!s.reboot_required);
        assert_eq!(s.comin, None);
    }
}
