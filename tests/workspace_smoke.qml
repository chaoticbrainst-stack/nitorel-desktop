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
            const pane = key => panel.panels.find(item => item.panelKey === key)
            const calendar = pane("calendar"), daily = pane("daily"), marks = pane("marks"), planner = pane("planner")
            const dump = pane("dump"), habit = pane("habit")
            if (step === 0) {
                openedAt = Date.now()
                panel.open("")
                step++
                return
            }
            if (step === 1) {
                if ((!calendar.events.length || daily.loadedDay === "" || !marks.loaded || planner.loadedFrom === "") && attempts++ < 30) return
                const capturing = Quickshell.env("NITOREL_SCREENSHOT_PATH") !== ""
                if (!check(panel.onboardingVisible === !capturing, "first-run dialog and persisted skip") ||
                    !check(panel.panels.length === 7 && panel.panels.every(item => item.visible), "seven default panels") ||
                    !check(JSON.stringify(panel.panelOrder) === '["tasks","habit","dump","calendar","planner","daily","marks"]', "module order") ||
                    !check(calendar.events.length === 1, "calendar fixture loaded") ||
                    !check(daily.draft.includes("Review the plan") && !daily.dirty, "daily note loaded from Marks: " + daily.detail) ||
                    !check(marks.items.length === 2 && marks.items[0].title === "<b>Read</b> this article", "Marks inbox loaded as plain data: " + marks.detail) ||
                    !check(marks.collections.length === 1, "Marks collections loaded") ||
                    !check(planner.entries.length === 2 && planner.groups[0].items.length === 2, "Planner week loaded: " + planner.detail)) return
                console.info("NITOREL_FIXTURE_DATA_READY_MS=" + (Date.now() - openedAt))
                const previousRow = panel.rowFor("tasks")
                panel.movePanel("tasks", 1)
                if (!check(panel.rowFor("tasks") === previousRow + 1, "reorder panel")) return
                panel.movePanel("tasks", -1)
                panel.setPanelVisible("habit", false)
                panel.focusedPanel = "marks"
                if (!check(panel.panelVisible("marks") && !panel.panelVisible("calendar"), "focus single pane")) return
                panel.focusedPanel = ""
                if (!check(!panel.panelVisible("habit") && panel.panelVisible("calendar"), "restore layout")) return
                panel.setPanelVisible("habit", true)
                marks.change(marks.items[0], { inbox: false })
                attempts = 0
                step++
                return
            }
            if (step === 2) {
                if (marks.items.some(item => item.id === "m1") && attempts++ < 30) return
                if (!check(marks.items.length === 1 && marks.items[0].id === "m2", "Marks item leaves the inbox after Done")) return
                marks.linkDraft = "nitorel.com/new"
                marks.addUrl()
                attempts = 0
                step++
                return
            }
            if (step === 3) {
                if (!marks.items.some(item => item.id === "m3") && attempts++ < 30) return
                if (!check(marks.items[0].url === "https://nitorel.com/new" && marks.linkDraft === "", "link added to the Marks inbox: " + marks.detail)) return
                daily.draft = "# Today\n\n- Saved from the desktop"
                daily.save(false)
                attempts = 0
                step++
                return
            }
            if (step === 4) {
                if ((daily.dirty || daily.savedAt === "") && attempts++ < 30) return
                if (!check(!daily.dirty && daily.updatedAt === 2, "daily note saved to Marks: " + daily.detail)) return
                daily.draft = "Edited elsewhere"
                daily.save(false)
                attempts = 0
                step++
                return
            }
            if (step === 5) {
                if (!daily.conflict && attempts++ < 30) return
                if (!check(daily.conflict && daily.draft === "Edited elsewhere", "daily conflict keeps the draft")) return
                daily.useMarksCopy()
                if (!check(daily.draft === "Changed in Marks" && !daily.dirty && !daily.conflict, "daily conflict takes the Marks copy")) return
                attempts = 0
                step++
                return
            }
            if (step === 6) {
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
            if (step === 7) {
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
            if (step === 8) {
                if (!(dump.loaded && dump.loadedList === "Work" && !dump.reading) && attempts++ < 30) return
                if (!check(dump.selectedList === "Work" && dump.notes[0].id === "w1", "rapid list switch settles on latest list")) return
                dump.draft = "Smoke capture"
                dump.submit()
                attempts = 0
                step++
                return
            }
            if (step === 9) {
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
            let surface = marks
            while (surface && surface.objectName !== "nitorelWorkspace") surface = surface.parent
            if (!check(surface && surface.grabToImage(result => {
                if (check(result.saveToFile(destination), "save native screenshot")) finish()
            }), "grab native surface")) return
        }
    }
}
