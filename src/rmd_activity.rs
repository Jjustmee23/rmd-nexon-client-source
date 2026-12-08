//! Which programs were used during a connection, as a proposal for the technician's report. Only program names
//! are noted: no window titles, key presses, screen contents or files. Off unless the portal switched it on for
//! this computer (option `rmd-activity-log`), and the person at the computer is told in the connection window.

use std::time::{Duration, Instant};

pub const OPTION: &str = "rmd-activity-log";
/// A program counts once it was in front this long, so that clicking past something is not noted.
const IN_FRONT_FOR: Duration = Duration::from_secs(4);
const MAX_PER_CONNECTION: u32 = 200;
/// Never noted: this app itself and the lock screen.
const IGNORED: [&str; 2] = ["rmd_nexon.exe", "lockapp.exe"];

#[derive(Default)]
pub struct ProgramLog {
    in_front: Option<(String, Instant)>,
    noted: Option<String>,
    count: u32,
}

impl ProgramLog {
    /// What is in front now. Returns a name when it has to be reported.
    pub fn observe(&mut self, program: Option<String>, now: Instant) -> Option<String> {
        let Some(program) = program.filter(|p| !IGNORED.iter().any(|i| p.eq_ignore_ascii_case(i)))
        else {
            self.in_front = None;
            return None;
        };
        match &self.in_front {
            Some((name, since)) if *name == program => {
                if now.duration_since(*since) < IN_FRONT_FOR
                    || self.noted.as_deref() == Some(program.as_str())
                    || self.count >= MAX_PER_CONNECTION
                {
                    return None;
                }
                self.noted = Some(program.clone());
                self.count += 1;
                Some(program)
            }
            _ => {
                self.in_front = Some((program, now));
                None
            }
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn at(start: Instant, seconds: u64) -> Instant {
        start + Duration::from_secs(seconds)
    }

    #[test]
    fn notes_a_program_once_after_it_stayed_in_front() {
        let mut log = ProgramLog::default();
        let t = Instant::now();
        let mmc = || Some("mmc.exe".to_owned());
        assert_eq!(log.observe(mmc(), t), None);
        assert_eq!(log.observe(mmc(), at(t, 2)), None);
        assert_eq!(log.observe(mmc(), at(t, 4)), mmc());
        assert_eq!(log.observe(mmc(), at(t, 60)), None);
    }

    #[test]
    fn skips_short_visits_its_own_windows_and_nothing_in_front() {
        let mut log = ProgramLog::default();
        let t = Instant::now();
        let name = |n: &str| Some(n.to_owned());
        assert_eq!(log.observe(name("a.exe"), t), None);
        assert_eq!(log.observe(name("b.exe"), at(t, 2)), None);
        assert_eq!(log.observe(name("a.exe"), at(t, 4)), None);
        assert_eq!(log.observe(name("RMD_nexon.exe"), at(t, 10)), None);
        assert_eq!(log.observe(name("RMD_nexon.exe"), at(t, 20)), None);
        assert_eq!(log.observe(None, at(t, 30)), None);
        assert_eq!(log.observe(name("a.exe"), at(t, 40)), None);
        assert_eq!(log.observe(name("a.exe"), at(t, 45)), name("a.exe"));
    }

    #[test]
    fn stops_at_the_limit() {
        let mut log = ProgramLog::default();
        let t = Instant::now();
        let mut noted = 0;
        for i in 0..(MAX_PER_CONNECTION as u64 + 20) {
            let name = Some(format!("p{i}.exe"));
            log.observe(name.clone(), at(t, i * 10));
            noted += log.observe(name, at(t, i * 10 + 5)).map_or(0, |_| 1);
        }
        assert_eq!(noted, MAX_PER_CONNECTION);
    }
}
