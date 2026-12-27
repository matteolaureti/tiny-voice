// Modified for Tiny Voice, 2026-12-27. See THIRD_PARTY.md for the changes.
//! Reuse of the big temporary buffers of a pass. A pass allocates and frees hundreds of buffers of 16 KiB to a few MiB;
//! allocators hand such sizes back to the system at once (Android: every use then faults its pages in again, ~15% of
//! the time of a pass on a phone), so they are kept here instead: `zeros` / `copy` take one, `give` returns it. At most
//! `CAP` values per type per thread are kept. Worker caches are released on thread exit.
//! Which buffer a caller gets never changes a result (they are zeroed or overwritten whole).

use alloc::vec::Vec;

/// A buffer of n zeros.
pub fn zeros(n: usize) -> Vec<f32> {
    if let Some(mut v) = imp::take(n) {
        v.clear();
        v.resize(n, 0.0);
        return v;
    }
    alloc::vec![0.0; n]
}

/// A buffer of n values the caller writes whole before reading any (a reused one keeps its old contents).
pub fn any(n: usize) -> Vec<f32> {
    if let Some(mut v) = imp::take(n) {
        v.resize(n, 0.0);
        return v;
    }
    alloc::vec![0.0; n]
}

/// A copy of x.
pub fn copy(x: &[f32]) -> Vec<f32> {
    if let Some(mut v) = imp::take(x.len()) {
        v.clear();
        v.extend_from_slice(x);
        return v;
    }
    x.to_vec()
}

/// A buffer of n `i8` zeros.
pub fn zeros_i8(n: usize) -> Vec<i8> {
    if let Some(mut v) = imp::take_i8(n) {
        v.clear();
        v.resize(n, 0);
        return v;
    }
    alloc::vec![0; n]
}

/// A buffer of n `i8` values the caller writes whole before reading any.
pub fn any_i8(n: usize) -> Vec<i8> {
    if let Some(mut v) = imp::take_i8(n) {
        v.resize(n, 0);
        return v;
    }
    alloc::vec![0; n]
}

pub use imp::{clear, give, give_i8};

#[cfg(feature = "std")]
mod imp {


    /// Smaller buffers are the allocator's business (values).
    const MIN: usize = 4096;
    /// Values kept at most (12 MiB).
    const CAP: usize = 1 << 20;

    struct Pool {
        free: Vec<Vec<f32>>,
        kept: usize, // sum of their capacities
        free_i8: Vec<Vec<i8>>,
        kept_i8: usize,
    }

    std::thread_local! {
        static POOL: std::cell::RefCell<Pool> = const {
            std::cell::RefCell::new(Pool { free: Vec::new(), kept: 0, free_i8: Vec::new(), kept_i8: 0 })
        };
    }

    /// The smallest kept buffer that holds n values (and at most 2n: a big one is not spent on a small need).
    pub fn take(n: usize) -> Option<Vec<f32>> {
        POOL.with_borrow_mut(|p| {
        if n < MIN {
            return None;
        }

        let i = (0..p.free.len()).filter(|&i| (n..=2 * n).contains(&p.free[i].capacity())).min_by_key(|&i| p.free[i].capacity())?;
        let v = p.free.swap_remove(i);
        p.kept -= v.capacity();
        Some(v)
        })
    }

    /// A buffer no longer needed.
    pub fn give(v: Vec<f32>) {
        POOL.with_borrow_mut(|p| {
        let c = v.capacity();
        if c < MIN {
            return;
        }

        if p.kept + c <= CAP {
            p.kept += c;
            p.free.push(v);
        }
        })
    }

    /// The smallest kept `i8` buffer that holds n values (and at most 2n).
    pub fn take_i8(n: usize) -> Option<Vec<i8>> {
        POOL.with_borrow_mut(|p| {
        if n < MIN {
            return None;
        }

        let i = (0..p.free_i8.len()).filter(|&i| (n..=2 * n).contains(&p.free_i8[i].capacity())).min_by_key(|&i| p.free_i8[i].capacity())?;
        let v = p.free_i8.swap_remove(i);
        p.kept_i8 -= v.capacity();
        Some(v)
        })
    }

    /// An `i8` buffer no longer needed.
    pub fn give_i8(v: Vec<i8>) {
        POOL.with_borrow_mut(|p| {
        let c = v.capacity();
        if c < MIN {
            return;
        }

        if p.kept_i8 + c <= CAP {
            p.kept_i8 += c;
            p.free_i8.push(v);
        }
        })
    }

    /// Frees every kept buffer.
    pub fn clear() {
        POOL.with_borrow_mut(|p| {
        let (free, free_i8) = {

            p.kept = 0;
            p.kept_i8 = 0;
            (core::mem::take(&mut p.free), core::mem::take(&mut p.free_i8))
        };
        drop(free);
        drop(free_i8);
        })
    }
}

#[cfg(not(feature = "std"))]
mod imp {
    use alloc::vec::Vec;

    pub fn take(_: usize) -> Option<Vec<f32>> {
        None
    }

    pub fn give(_: Vec<f32>) {}

    pub fn take_i8(_: usize) -> Option<Vec<i8>> {
        None
    }

    pub fn give_i8(_: Vec<i8>) {}

    pub fn clear() {}
}
