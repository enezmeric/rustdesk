//! "Send file" in a session that somebody on this computer has accepted: whoever may use the screen,
//! and the files with it, is not asked about a second time.
//!
//! What the other side calls itself proves nothing, everybody can say it. The id of the session does:
//! 64 random bits made by the side that connects, told to nobody but this computer and only through
//! the encrypted connection. It has to be that of a connection which is open at this moment; there
//! is no grace period after the end.
//!
//! The connection for files is on loan from that of the screen and ends with it, or with its
//! permission for files.

use std::{
    collections::VecDeque,
    sync::{
        atomic::{AtomicBool, Ordering},
        Arc,
    },
};

/// Why the other side is told that its files have ended. With "manually" it does not come back by
/// itself, and before 1.8 nobody has a loan.
pub const ENDED_WITH_SCREEN: &str = "Closed manually with the screen session";

/// How many ids are remembered that others may have read.
const MAX_EXPOSED: usize = 4096;

/// A connection that wants to be let in.
pub struct Request<'a> {
    pub peer: (&'a str, &'a str),
    pub session_id: u64,
    pub is_for_files: bool,
    /// Encrypted with a key that only the two sides have.
    pub is_secured: bool,
    /// The setting of this computer.
    pub is_allowed: bool,
}

/// A connection that has been let in and has not ended.
pub struct Live<'a> {
    /// Id and name, as the other side tells them.
    pub peer: (&'a str, &'a str),
    pub session_id: u64,
    pub is_screen: bool,
    /// See `lends`.
    pub lends_files: bool,
}

/// Whether the files go with a screen session. On an unencrypted connection others may have read the
/// id of the session.
pub fn lends(is_screen: bool, is_secured: bool, is_file_permission_on: bool) -> bool {
    is_screen && is_secured && is_file_permission_on
}

/// Which of the `live` connections belongs to who sent `request`, counted from 0.
pub fn lender_of<'a>(request: &Request, live: impl IntoIterator<Item = Live<'a>>) -> Option<usize> {
    let can_borrow = request.is_for_files
        && request.is_secured
        && request.is_allowed
        // What a client sends that has no such id.
        && request.session_id != 0;
    if !can_borrow {
        return None;
    }
    live.into_iter().position(|live| {
        live.is_screen
            && live.lends_files
            && live.session_id == request.session_id
            && live.peer == request.peer
    })
}

/// The side of the screen connection. Dropped with it.
pub struct Lender {
    is_lending: bool,
    is_barred: bool,
    loans: Vec<Arc<Shared>>,
}

/// The side of the connection for files.
pub struct Loan(Arc<Shared>);

struct Shared {
    has_ended: AtomicBool,
    /// Wakes the connection for files. It is called under the lock of the connections.
    wake: Box<dyn Fn() + Send + Sync>,
}

impl Lender {
    pub fn new(is_lending: bool) -> Self {
        Self {
            is_lending,
            is_barred: false,
            loans: Vec::new(),
        }
    }

    pub fn is_lending(&self) -> bool {
        self.is_lending
    }

    /// Without the permission what is on loan ends.
    pub fn set(&mut self, is_lending: bool) {
        self.is_lending = is_lending && !self.is_barred;
        if !self.is_lending {
            self.end_loans();
        }
    }

    /// For good: the id of the session is no secret any more.
    pub fn bar(&mut self) {
        self.is_barred = true;
        self.set(false);
    }

    pub fn lend(&mut self, wake: impl Fn() + Send + Sync + 'static) -> Option<Loan> {
        if !self.is_lending {
            return None;
        }
        self.loans.retain(|loan| Arc::strong_count(loan) > 1);
        let shared = Arc::new(Shared {
            has_ended: AtomicBool::new(false),
            wake: Box::new(wake),
        });
        self.loans.push(shared.clone());
        Some(Loan(shared))
    }

    fn end_loans(&mut self) {
        for loan in self.loans.drain(..) {
            loan.has_ended.store(true, Ordering::SeqCst);
            (loan.wake)();
        }
    }
}

impl Drop for Lender {
    fn drop(&mut self) {
        self.end_loans();
    }
}

impl Loan {
    pub fn has_ended(&self) -> bool {
        self.0.has_ended.load(Ordering::SeqCst)
    }
}

/// Ids of sessions that came over an unencrypted connection.
#[derive(Default)]
pub struct Exposed(VecDeque<u64>);

impl Exposed {
    pub fn insert(&mut self, session_id: u64) {
        if session_id == 0 || self.contains(session_id) {
            return;
        }
        if self.0.len() == MAX_EXPOSED {
            self.0.pop_front();
        }
        self.0.push_back(session_id);
    }

    pub fn contains(&self, session_id: u64) -> bool {
        self.0.contains(&session_id)
    }
}

/// The id to send with a login, at the side that connects: that of the session only where nobody else
/// can read it, otherwise `fresh`. A computer reached by its address (`is_direct`) is never encrypted
/// and lends nothing; it needs the id to know a password again. From then on the id is `is_exposed`.
pub fn id_to_send(
    session_id: u64,
    fresh: u64,
    is_secured: bool,
    is_direct: bool,
    is_exposed: &mut bool,
) -> u64 {
    if !is_secured && is_direct {
        *is_exposed = true;
        return session_id;
    }
    if is_secured && !*is_exposed {
        return session_id;
    }
    fresh.max(1)
}

#[cfg(test)]
mod tests {
    use super::*;

    const ID: u64 = 0x5eed_0123_4567_89ab;

    fn request() -> Request<'static> {
        Request {
            peer: ("123456789", "Ayşe"),
            session_id: ID,
            is_for_files: true,
            is_secured: true,
            is_allowed: true,
        }
    }

    fn live() -> Live<'static> {
        Live {
            peer: ("123456789", "Ayşe"),
            session_id: ID,
            is_screen: true,
            lends_files: true,
        }
    }

    fn lends_to<'a>(request: &Request, live: impl IntoIterator<Item = Live<'a>>) -> bool {
        lender_of(request, live).is_some()
    }

    #[test]
    fn test_live_session_is_not_asked_again() {
        assert!(lends_to(&request(), [live()]));
        let other = Live {
            peer: ("987654321", "Ali"),
            session_id: 7,
            ..live()
        };
        assert_eq!(lender_of(&request(), [other, live()]), Some(1));
    }

    #[test]
    fn test_known_number_alone_proves_nothing() {
        for session_id in [0, 1, ID - 1, ID ^ (1 << 63)] {
            assert!(!lends_to(
                &Request {
                    session_id,
                    ..request()
                },
                [live()]
            ));
        }
        // Nor two clients that send no id.
        assert!(!lends_to(
            &Request {
                session_id: 0,
                ..request()
            },
            [Live {
                session_id: 0,
                ..live()
            }]
        ));
    }

    #[test]
    fn test_id_of_another_peer() {
        for peer in [("987654321", "Ayşe"), ("123456789", "Ali")] {
            assert!(!lends_to(&Request { peer, ..request() }, [live()]));
        }
    }

    #[test]
    fn test_ended_session() {
        assert!(!lends_to(&request(), []));
    }

    #[test]
    fn test_files_not_allowed() {
        assert!(!lends_to(
            &Request {
                is_allowed: false,
                ..request()
            },
            [live()]
        ));
        // Switched off for this connection.
        assert!(!lends_to(
            &request(),
            [Live {
                lends_files: false,
                ..live()
            }]
        ));
    }

    #[test]
    fn test_only_files_of_a_screen_session() {
        assert!(!lends_to(
            &Request {
                is_for_files: false,
                ..request()
            },
            [live()]
        ));
        assert!(!lends_to(
            &request(),
            [Live {
                is_screen: false,
                ..live()
            }]
        ));
    }

    #[test]
    fn test_unencrypted() {
        assert!(!lends_to(
            &Request {
                is_secured: false,
                ..request()
            },
            [live()]
        ));
        assert!(lends(true, true, true));
        assert!(!lends(true, false, true));
        assert!(!lends(false, true, true));
        assert!(!lends(true, true, false));
    }

    fn lend(lender: &mut Lender) -> (Option<Loan>, Arc<AtomicBool>) {
        let woken = Arc::new(AtomicBool::new(false));
        let wake = woken.clone();
        let loan = lender.lend(move || wake.store(true, Ordering::SeqCst));
        (loan, woken)
    }

    #[test]
    fn test_loans_end_with_the_screen_session() {
        let mut lender = Lender::new(true);
        let (first, first_woken) = lend(&mut lender);
        let (second, second_woken) = lend(&mut lender);
        let (first, second) = (first.unwrap(), second.unwrap());
        assert!(!first.has_ended() && !second.has_ended());
        assert!(!first_woken.load(Ordering::SeqCst));
        drop(lender);
        assert!(first.has_ended() && second.has_ended());
        assert!(first_woken.load(Ordering::SeqCst) && second_woken.load(Ordering::SeqCst));
    }

    #[test]
    fn test_loans_end_with_the_permission() {
        let mut lender = Lender::new(true);
        let (loan, woken) = lend(&mut lender);
        let loan = loan.unwrap();
        lender.set(true);
        assert!(!loan.has_ended());
        lender.set(false);
        assert!(loan.has_ended() && woken.load(Ordering::SeqCst));
        assert!(lend(&mut lender).0.is_none());
        // Allowed again: for a new one, not for what has ended.
        lender.set(true);
        assert!(loan.has_ended());
        assert!(lend(&mut lender).0.is_some());
        assert!(lend(&mut Lender::new(false)).0.is_none());
    }

    #[test]
    fn test_exposed_id_ends_lending_for_good() {
        let mut lender = Lender::new(true);
        let loan = lend(&mut lender).0.unwrap();
        lender.bar();
        assert!(loan.has_ended());
        lender.set(true);
        assert!(!lender.is_lending() && lend(&mut lender).0.is_none());

        let mut exposed = Exposed::default();
        exposed.insert(0);
        assert!(!exposed.contains(0));
        exposed.insert(ID);
        exposed.insert(ID);
        assert!(exposed.contains(ID) && !exposed.contains(ID + 1));
        for i in 1..MAX_EXPOSED as u64 {
            exposed.insert(i);
        }
        assert!(exposed.contains(ID));
        exposed.insert(MAX_EXPOSED as u64);
        assert!(!exposed.contains(ID) && exposed.0.len() == MAX_EXPOSED);
    }

    #[test]
    fn test_id_is_never_sent_unencrypted() {
        let mut is_exposed = false;
        assert_eq!(id_to_send(ID, 7, true, false, &mut is_exposed), ID);
        // The same session, connected again without encryption, and then with it.
        assert_eq!(id_to_send(ID, 7, false, false, &mut is_exposed), 7);
        assert_eq!(id_to_send(ID, 0, false, false, &mut is_exposed), 1);
        assert!(!is_exposed);
        assert_eq!(id_to_send(ID, 7, true, false, &mut is_exposed), ID);
        // By address it is, and is no secret from then on.
        assert_eq!(id_to_send(ID, 7, false, true, &mut is_exposed), ID);
        assert!(is_exposed);
        for is_direct in [false, true] {
            assert_eq!(id_to_send(ID, 7, true, is_direct, &mut is_exposed), 7);
        }
    }
}
