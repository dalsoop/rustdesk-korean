//! Korean fork: Crosswall Support's login, a child of `connection` so it can use the connection's
//! own helpers. One code for one local request, then the local click (src/crosswall_pairing.rs).
use super::*;
use crate::crosswall::pairing::{self, Verdict};

impl Connection<'_> {
    /// Answers a desktop login request. `false` ends the connection.
    pub(super) async fn crosswall_login(&mut self, lr: LoginRequest) -> bool {
        self.stream.set_send_timeout(SEND_TIMEOUT_VIDEO);
        let id = self.inner.id();
        match pairing::check(id, &lr.password[..], &self.hash.salt, &self.hash.challenge).await {
            // Nobody at this PC asked for support: no prompt, no window, no detail.
            Verdict::NoSlot => {
                self.send_login_error_before_close("Connection not allowed").await;
                false
            }
            // A stock client then asks its operator for the password: the code read out by phone.
            Verdict::Empty => {
                self.send_login_error(crate::client::LOGIN_MSG_PASSWORD_EMPTY).await;
                true
            }
            Verdict::Wrong { exhausted } => {
                sleep(pairing::WRONG_DELAY.as_secs_f32()).await;
                if exhausted {
                    self.send_login_error_before_close(crate::client::LOGIN_MSG_PASSWORD_WRONG)
                        .await;
                    return false;
                }
                self.send_login_error(crate::client::LOGIN_MSG_PASSWORD_WRONG).await;
                true
            }
            // Only now does the person at the PC see a request, and only their click admits it.
            Verdict::Paired => {
                #[cfg(not(any(target_os = "android", target_os = "ios")))]
                self.try_start_cm_ipc();
                self.try_start_cm(lr.my_id, lr.my_name, false);
                self.send_login_error(crate::client::LOGIN_MSG_NO_PASSWORD_ACCESS).await;
                true
            }
        }
    }
}
