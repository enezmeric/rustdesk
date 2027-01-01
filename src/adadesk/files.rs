//! "Send file" in a session that somebody on this computer has accepted: whoever may use the screen,
//! and the files with it, is not asked about a second time.
//!
//! What the other side calls itself proves nothing, everybody can say it. The id of the session does:
//! 64 random bits made by the side that connects, told to nobody but this computer and only through
//! the encrypted connection. It has to be that of a connection which is open at this moment; there
//! is no grace period after the end.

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

/// Whether `request` comes from who has one of the `live` sessions.
pub fn is_part_of<'a>(request: &Request, live: impl IntoIterator<Item = Live<'a>>) -> bool {
    request.is_for_files
        && request.is_secured
        && request.is_allowed
        // What a client sends that has no such id.
        && request.session_id != 0
        && live.into_iter().any(|live| {
            live.is_screen
                && live.lends_files
                && live.session_id == request.session_id
                && live.peer == request.peer
        })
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

    #[test]
    fn test_live_session_is_not_asked_again() {
        assert!(is_part_of(&request(), [live()]));
        let other = Live {
            peer: ("987654321", "Ali"),
            session_id: 7,
            ..live()
        };
        assert!(is_part_of(&request(), [other, live()]));
    }

    #[test]
    fn test_known_number_alone_proves_nothing() {
        for session_id in [0, 1, ID - 1, ID ^ (1 << 63)] {
            assert!(!is_part_of(
                &Request {
                    session_id,
                    ..request()
                },
                [live()]
            ));
        }
        // Nor two clients that send no id.
        assert!(!is_part_of(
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
            assert!(!is_part_of(&Request { peer, ..request() }, [live()]));
        }
    }

    #[test]
    fn test_ended_session() {
        assert!(!is_part_of(&request(), []));
    }

    #[test]
    fn test_files_not_allowed() {
        assert!(!is_part_of(
            &Request {
                is_allowed: false,
                ..request()
            },
            [live()]
        ));
        // Switched off for this connection.
        assert!(!is_part_of(
            &request(),
            [Live {
                lends_files: false,
                ..live()
            }]
        ));
    }

    #[test]
    fn test_only_files_of_a_screen_session() {
        assert!(!is_part_of(
            &Request {
                is_for_files: false,
                ..request()
            },
            [live()]
        ));
        assert!(!is_part_of(
            &request(),
            [Live {
                is_screen: false,
                ..live()
            }]
        ));
    }

    #[test]
    fn test_unencrypted() {
        assert!(!is_part_of(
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
}
