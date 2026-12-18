use std::process::ExitCode;

fn main() -> ExitCode {
    safe_fetch::process::run(
        env!("CARGO_BIN_NAME"),
        "SAFE_FETCH_GH_BIN",
        safe_fetch::gh_policy::build_arguments,
        ExitCode::from(2),
    )
}
