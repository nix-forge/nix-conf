//! Whether this computer's keyboard and pointer are at rest.
use crate::Result;
use std::sync::{Arc, Condvar, Mutex, PoisonError};
use wayland_client::{
    Connection, Dispatch, EventQueue, QueueHandle, delegate_noop,
    globals::{GlobalListContents, registry_queue_init},
    protocol::{wl_registry, wl_seat::WlSeat},
};
use wayland_protocols::ext::idle_notify::v1::client::{
    ext_idle_notification_v1::{self, ExtIdleNotificationV1},
    ext_idle_notifier_v1::ExtIdleNotifierV1,
};

const REST_MILLISECONDS: u32 = 2000;

#[derive(Clone, Default)]
pub struct Idle(Arc<(Mutex<bool>, Condvar)>);

impl Idle {
    fn set(&self, idle: bool) {
        *self.0.0.lock().unwrap_or_else(PoisonError::into_inner) = idle;
        self.0.1.notify_all();
    }

    pub fn get(&self) -> bool {
        *self.0.0.lock().unwrap_or_else(PoisonError::into_inner)
    }

    pub fn wait(&self) {
        let guard = self.0.0.lock().unwrap_or_else(PoisonError::into_inner);
        drop(
            self.0
                .1
                .wait_while(guard, |idle| !*idle)
                .unwrap_or_else(PoisonError::into_inner),
        );
    }
}

pub struct Watcher {
    idle: Idle,
    _notification: Option<ExtIdleNotificationV1>,
}

impl Watcher {
    /// Subscribe to the session's idle state.
    pub fn connect() -> Result<(EventQueue<Self>, Self)> {
        let connection = Connection::connect_to_env()?;
        let (globals, queue) = registry_queue_init::<Self>(&connection)?;
        let handle = queue.handle();
        let seat: WlSeat = globals.bind(&handle, 1..=1, ())?;
        // Version 2 reports input itself, whatever video or background work inhibits.
        let notifier: ExtIdleNotifierV1 = globals.bind(&handle, 2..=2, ())?;
        let notification =
            notifier.get_input_idle_notification(REST_MILLISECONDS, &seat, &handle, ());
        Ok((
            queue,
            Self {
                idle: Idle::default(),
                _notification: Some(notification),
            },
        ))
    }

    pub fn idle(&self) -> Idle {
        self.idle.clone()
    }
}

impl Dispatch<ExtIdleNotificationV1, ()> for Watcher {
    fn event(
        state: &mut Self,
        _: &ExtIdleNotificationV1,
        event: ext_idle_notification_v1::Event,
        (): &(),
        _: &Connection,
        _: &QueueHandle<Self>,
    ) {
        match event {
            ext_idle_notification_v1::Event::Idled => state.idle.set(true),
            ext_idle_notification_v1::Event::Resumed => state.idle.set(false),
            _ => {}
        }
    }
}

impl Dispatch<wl_registry::WlRegistry, GlobalListContents> for Watcher {
    fn event(
        _: &mut Self,
        _: &wl_registry::WlRegistry,
        _: wl_registry::Event,
        _: &GlobalListContents,
        _: &Connection,
        _: &QueueHandle<Self>,
    ) {
    }
}

delegate_noop!(Watcher: ignore WlSeat);
delegate_noop!(Watcher: ExtIdleNotifierV1);
