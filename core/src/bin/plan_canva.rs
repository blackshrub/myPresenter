//! The myPlan worker runs as the gateway service account in an isolated job folder.
use std::io::{self, Read};

fn main() {
    let mut url = String::new();
    let id = std::env::args().nth(1).unwrap_or_default();
    // Old gateways do not have a booth rate yet. Keep the full source.
    let rate = std::env::args().nth(2).unwrap_or_else(|| "60".into()).parse().expect("booth frame rate");
    io::stdin().take(2049).read_to_string(&mut url).expect("public view link");
    let result = core::import::prepare_package(&url, &id, std::path::Path::new("."), rate, |done, total| {
        println!("{}", serde_json::json!({"completed":done,"total":total}));
    });
    match result {
        Ok(summary) => println!("{summary}"),
        Err(error) => {
            println!("{}", serde_json::json!({"error":error}));
            std::process::exit(1);
        }
    }
}
