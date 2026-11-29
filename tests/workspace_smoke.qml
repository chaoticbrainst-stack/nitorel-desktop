import QtQuick
import Quickshell
import "plugin" as Plugin

ShellRoot {
    Plugin.Panel { id: panel }
    Timer {
        interval: 150
        repeat: true
        running: true
        property int step: 0
        property int attempts: 0
        property double openedAt: 0

        function check(value, what) {
            if (!value) {
                console.error("NITOREL_SMOKE_FAILED " + what)
                Qt.exit(1)
            }
            return value
        }

        onTriggered: {
            const vault = panel.panels.find(pane => pane.panelKey === "vault")
            const calendar = panel.panels.find(pane => pane.panelKey === "calendar")
            const daily = panel.panels.find(pane => pane.panelKey === "daily")
            if (step === 0) {
                openedAt = Date.now()
                panel.open("")
                step++
                return
            }
            if (step === 1) {
                if ((!vault.notes.includes("Fixture.md") || !daily.loadedKey || !calendar.events.length) && attempts++ < 30) return
                const capturing = Quickshell.env("NITOREL_SCREENSHOT_PATH") !== ""
                if (!check(panel.onboardingVisible === !capturing, "first-run dialog and persisted skip")) return
                if (!check(panel.panels.length === 7 && panel.panels.every(pane => pane.visible), "seven default panels") ||
                    !check(vault.notes.includes("Fixture.md"), "real fixture vault read: " + vault.detail + " configured=" + vault.configured + " list=" + JSON.stringify(vault.notes)) ||
                    !check(daily.notePath.startsWith("Daily/"), "daily note loaded") ||
                    !check(calendar.events.length === 1, "calendar fixture loaded")) return
                console.info("NITOREL_FIXTURE_DATA_READY_MS=" + (Date.now() - openedAt))
                const previousRow = panel.rowFor("tasks")
                panel.movePanel("tasks", 1)
                if (!check(panel.rowFor("tasks") === previousRow + 1, "reorder panel")) return
                panel.movePanel("tasks", -1)
                panel.setPanelVisible("habit", false)
                panel.focusedPanel = "vault"
                if (!check(panel.panelVisible("vault") && !panel.panelVisible("calendar"), "focus single pane")) return
                panel.focusedPanel = ""
                if (!check(!panel.panelVisible("habit") && panel.panelVisible("calendar"), "restore layout")) return
                panel.setPanelVisible("habit", true)
                vault.openNote("Fixture.md")
                attempts = 0
                step++
                return
            }
            const dump = panel.panels.find(pane => pane.panelKey === "dump")
            if (step === 2) {
                if ((!vault.noteRevision || !vault.savedText.includes("Fixture note")) && attempts++ < 15) return
                if (!check(vault.savedText.includes("Fixture note"), "open fixture Markdown")) return
                attempts = 0
                step++
                return
            }
            if (step === 3) {
                if (!dump.loaded && attempts++ < 30) return
                if (!check(dump.selectedList === "" && dump.notes.length === 1 && dump.notes[0].id === "i1", "Dump inbox loaded: " + dump.detail) ||
                    !check(dump.lists.length === 10 && dump.lists[0] === "Work" && dump.lists[5] === "Öğren", "Dump list names loaded") ||
                    !check(dump.displayText(dump.notes[0].text) === "Inbox thought" && dump.hashtags(dump.notes[0].text)[0] === "#idea", "Dump tags split from text") ||
                    !check(JSON.stringify(dump.tags) === '["idea"]', "Dump tag suggestions loaded")) return
                dump.selectList("Work")
                attempts = 0
                step++
                return
            }
            if (step === 4) {
                if (!(dump.loaded && dump.loadedList === "Work") && attempts++ < 30) return
                if (!check(dump.notes.length === 1 && dump.notes[0].id === "w1", "Dump list notes loaded: " + dump.detail) ||
                    !check(dump.displayText(dump.notes[0].text) === "Ship release", "current list link hidden")) return
                dump.selectList("")
                if (!check(dump.loaded && dump.notes[0].id === "i1", "cached Inbox shown without waiting")) return
                dump.selectList("Work")
                attempts = 0
                step++
                return
            }
            if (step === 5) {
                if (!(dump.loaded && dump.loadedList === "Work" && !dump.reading) && attempts++ < 30) return
                if (!check(dump.selectedList === "Work" && dump.notes[0].id === "w1", "rapid list switch settles on latest list")) return
                dump.draft = "Smoke capture"
                dump.submit()
                attempts = 0
                step++
                return
            }
            const habit = panel.panels.find(pane => pane.panelKey === "habit")
            if (step === 6) {
                if (!dump.notes.some(note => note.id === "new") && attempts++ < 30) return
                if (!check(dump.selectedList === "Work" && dump.notes[0].id === "new", "Dump list refreshed after capture: " + dump.detail) ||
                    !check(dump.draft === "", "Dump draft cleared after acknowledged save") ||
                    !check(habit.habits.length === 1 && !habit.busy, "Habit loaded before check-in")) return
                habit.change(habit.habits[0], 20)
                attempts = 0
                step++
                return
            }
            if (!(habit.habits[0]?.complete === true) && attempts++ < 30) return
            if (!check(habit.habits[0].complete === true && habit.doneCount === 1, "Habit check-in acknowledged and refreshed: " + habit.detail)) return
            running = false
            function finish() {
                panel.close()
                if (!check(!panel.opened, "close window")) return
                console.info("NITOREL_QML_SMOKE_PASSED")
                Qt.quit()
            }
            const destination = Quickshell.env("NITOREL_SCREENSHOT_PATH")
            if (!destination) {
                finish()
                return
            }
            let surface = vault
            while (surface && surface.objectName !== "nitorelWorkspace") surface = surface.parent
            if (!check(surface && surface.grabToImage(result => {
                if (check(result.saveToFile(destination), "save native screenshot")) finish()
            }), "grab native surface")) return
        }
    }
}
