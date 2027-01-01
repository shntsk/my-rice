
// Appended only to the CI copy of app_tray.rs. tests/tray.py supplies the real session bus.
#[test]
fn tray_bridge() {
    fn wait_for(predicate: impl Fn() -> bool) {
        for _ in 0..150 {
            if predicate() { return; }
            thread::sleep(std::time::Duration::from_millis(20));
        }
        panic!("timed out waiting for tray state");
    }

    wait_for(|| Tray::read().items.len() == 2);
    let item = Tray::read().items[0].clone();
    assert_eq!(item.title, "Demo");
    assert!(std::path::Path::new(&item.icon).is_file());
    open(item.key, Button::Right, vec![0], "test".into());
    wait_for(|| Tray::read().menu.len() == 2);
    let submenu = Tray::read().menu[1].action.clone();
    activate(submenu, Button::Left, "test".into());
    wait_for(|| Tray::read().menu.first().is_some_and(|entry| entry.label.ends_with("Back")));
    let choice = Tray::read().menu[1].action.clone();
    activate(choice, Button::Left, "test".into());
    assert!(Tray::read().menu.is_empty());
    // The test app changes its title after receiving the menu event.
    wait_for(|| Tray::read().items[0].title == "Selected");
}
