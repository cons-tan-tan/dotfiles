use std::process::ExitCode;

fn main() -> ExitCode {
    safe_fetch::process::run(
        env!("CARGO_BIN_NAME"),
        "SAFE_FETCH_CURL_BIN",
        safe_fetch::curl_policy::build_arguments,
        ExitCode::FAILURE,
    )
}
