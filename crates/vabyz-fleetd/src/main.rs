//! `vabyz-fleetd` : démon du parc vabyzOS.
//!
//! Sur chaque machine du VPN (agent) : `GET /v1/machine` → état de la machine.
//! Sur le serveur du parc (hub) : en plus, `GET /v1/fleet` → état de tout le parc.
//!
//! Lecture seule. Le port n'est pas ouvert dans le pare-feu : seul le VPN (tailscale0,
//! interface de confiance) y accède. Configuration : /etc/vabyzos/fleet.json (écrite par
//! NixOS), ou le chemin passé en premier argument.

mod hub;
mod local;

use std::process::ExitCode;

use tiny_http::{Header, Method, Response, Server};
use vabyz_core::fleet::{CONFIG_PATH, Config};

fn json_response<T: serde::Serialize>(value: &T) -> Response<std::io::Cursor<Vec<u8>>> {
    let body = serde_json::to_vec(value).unwrap_or_default();
    let header = Header::from_bytes("Content-Type", "application/json").expect("en-tête valide");
    Response::from_data(body).with_header(header)
}

fn main() -> ExitCode {
    let path = std::env::args()
        .nth(1)
        .unwrap_or_else(|| CONFIG_PATH.to_string());
    let config: Config = match std::fs::read_to_string(&path)
        .map_err(|e| e.to_string())
        .and_then(|t| serde_json::from_str(&t).map_err(|e| e.to_string()))
    {
        Ok(c) => c,
        Err(e) => {
            eprintln!("vabyz-fleetd : configuration {path} illisible : {e}");
            return ExitCode::FAILURE;
        }
    };

    let addr = format!("0.0.0.0:{}", config.port);
    let server = match Server::http(&addr) {
        Ok(s) => s,
        Err(e) => {
            eprintln!("vabyz-fleetd : écoute sur {addr} impossible : {e}");
            return ExitCode::FAILURE;
        }
    };
    let role = if config.is_hub() {
        "agent + hub"
    } else {
        "agent"
    };
    eprintln!("vabyz-fleetd : {} ({role}) écoute sur {addr}", config.name);

    let paths = local::Paths::default();
    // Une requête à la fois suffit : le hub interroge les agents en parallèle lui-même.
    for request in server.incoming_requests() {
        let response = match (request.method(), request.url()) {
            (Method::Get, "/v1/machine") => json_response(&local::machine_state(&config, &paths)),
            (Method::Get, "/v1/fleet") if config.is_hub() => {
                let me = local::machine_state(&config, &paths);
                json_response(&hub::fleet_status(&config, me))
            }
            _ => Response::from_string("introuvable\n").with_status_code(404),
        };
        if let Err(e) = request.respond(response) {
            eprintln!("vabyz-fleetd : réponse impossible : {e}");
        }
    }
    ExitCode::SUCCESS
}
