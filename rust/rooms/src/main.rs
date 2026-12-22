use playtable_rooms::{App, Config, keep_time, router};
use std::{env, io, net::SocketAddr, str::FromStr, time::Duration};
use tokio::signal::unix::{SignalKind, signal};

fn setting<T: FromStr>(name: &str, default: T) -> T {
    match env::var(name) {
        Ok(raw) => raw
            .parse()
            .unwrap_or_else(|_| panic!("{name} inválido: {raw}")),
        Err(_) => default,
    }
}

fn main() -> io::Result<()> {
    // Uma fila de execução evita acordar outro núcleo em máquinas de uma ou
    // duas CPUs. ROOMS_WORKERS aumenta isso em servidores maiores.
    let workers: usize = setting("ROOMS_WORKERS", 1);
    let mut runtime = if workers <= 1 {
        tokio::runtime::Builder::new_current_thread()
    } else {
        let mut builder = tokio::runtime::Builder::new_multi_thread();
        builder.worker_threads(workers);
        builder
    };
    runtime.enable_all().build()?.block_on(run())
}

async fn run() -> io::Result<()> {
    let host = setting("ROOMS_HOST", "127.0.0.1".to_owned());
    let port: u16 = setting("ROOMS_PORT", 8092);
    let default = Config::default();
    let app = App::new(Config {
        max_rooms: setting("ROOMS_MAX_ROOMS", default.max_rooms),
        max_links: setting("ROOMS_MAX_LINKS", default.max_links),
        links_per_ip: setting("ROOMS_LINKS_PER_IP", default.links_per_ip),
        hellos_per_minute: setting("ROOMS_HELLOS_PER_MINUTE", default.hellos_per_minute),
        trust_proxy: setting("ROOMS_TRUST_PROXY", 0u8) == 1,
        friends_secret: setting("FRIENDS_SECRET", String::new()),
        max_people: setting("FRIENDS_MAX_PEOPLE", default.max_people),
        friend_calls_per_minute: setting(
            "FRIENDS_CALLS_PER_MINUTE",
            default.friend_calls_per_minute,
        ),
    });
    let listener = tokio::net::TcpListener::bind((host.as_str(), port)).await?;
    println!("rooms listening on {}", listener.local_addr()?);
    tokio::spawn(keep_time(app.clone()));

    let closing = app.clone();
    let stop = async move {
        let mut term = signal(SignalKind::terminate()).expect("SIGTERM");
        tokio::select! {
            _ = term.recv() => {}
            _ = tokio::signal::ctrl_c() => {}
        }
        closing.stop();
        // Dá tempo de o aviso de reinício sair antes de o processo terminar.
        for _ in 0..30 {
            if closing.links() == 0 {
                break;
            }
            tokio::time::sleep(Duration::from_millis(100)).await;
        }
    };
    use axum::serve::ListenerExt;
    // Jogada é pequena e urgente: não espera outra para dividir o cabeçalho.
    let listener = listener.tap_io(|tcp| {
        let _ = tcp.set_nodelay(true);
    });
    let service = router(app).into_make_service_with_connect_info::<SocketAddr>();
    tokio::select! {
        served = async { axum::serve(listener, service).await } => served,
        () = stop => Ok(()),
    }
}
