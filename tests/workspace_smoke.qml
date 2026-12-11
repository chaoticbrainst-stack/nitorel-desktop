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
            const pane = key => panel.allPanes.find(item => item.panelKey === key)
            const calendar = pane("calendar"), daily = pane("daily"), marks = pane("marks"), planner = pane("planner")
            const dump = pane("dump"), habit = pane("habit"), contour = pane("contour"), library = pane("marksLibrary")
            if (step === 0) {
                openedAt = Date.now()
                panel.open("")
                step++
                return
            }
            if (step === 1) {
                if ((!calendar.events.length || !marks.loaded || planner.loadedFrom === "") && attempts++ < 30) return
                const capturing = Quickshell.env("NITOREL_SCREENSHOT_PATH") !== ""
                if (!check(panel.onboardingVisible === !capturing, "first-run dialog and persisted skip") ||
                    !check(panel.route === "home", "opens on the home") ||
                    !check(panel.panels.length === 5 && panel.panels.every(item => item.visible), "five home summaries") ||
                    !check(!daily.visible && !contour.visible && !pane("tasks").visible, "detail-only panes stay off the home") ||
                    !check(JSON.stringify(panel.panelOrder) === '["habit","planner","calendar","marks","dump"]', "module order") ||
                    !check(calendar.strip && calendar.events.length === 1, "calendar week strip loaded") ||
                    !check(marks.items.length === 2 && marks.items[0].title === "<b>Read</b> this article", "Marks inbox loaded as plain data: " + marks.detail) ||
                    !check(marks.collections.length === 2, "Marks collections loaded") ||
                    !check(planner.entries.length === 2 && planner.groups[0].items.length === 2, "Day week loaded: " + planner.detail)) return
                console.info("NITOREL_FIXTURE_DATA_READY_MS=" + (Date.now() - openedAt))
                const previousRow = panel.rowFor("habit")
                panel.movePanel("habit", 1)
                if (!check(panel.rowFor("habit") === previousRow + 1, "reorder panel")) return
                panel.movePanel("habit", -1)
                panel.go("dump")
                if (!check(dump.visible && dump.expanded && !habit.visible && !marks.visible, "Dump page shows only Dump")) return
                panel.go("calendar")
                if (!check(calendar.visible && !calendar.strip && pane("tasks").visible, "calendar page shows the full calendar and tasks")) return
                panel.go("settings")
                if (!check(panel.route === "settings" && !marks.visible && panel.settingsPage.visible && panel.settingsPage.embedded &&
                           !panel.settingsPage.modal && panel.settingsPage.width > 1000 && panel.settingsPage.y > 60, "settings page fills the content below the top bar")) return
                panel.go("home")
                if (!check(marks.visible && habit.visible && calendar.strip, "back to the home")) return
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
                panel.go("day")
                if (!check(planner.visible && daily.visible && !marks.visible, "Day page shows the planner and daily note")) return
                attempts = 0
                step++
                return
            }
            if (step === 4) {
                if (daily.loadedDay === "" && attempts++ < 30) return
                if (!check(daily.draft.includes("Review the plan") && !daily.dirty, "daily note loaded from Marks: " + daily.detail)) return
                daily.draft = "# Today\n\n- Saved from the desktop"
                daily.save(false)
                attempts = 0
                step++
                return
            }
            if (step === 5) {
                if ((daily.dirty || daily.savedAt === "") && attempts++ < 30) return
                if (!check(!daily.dirty && daily.updatedAt === 2, "daily note saved to Marks: " + daily.detail)) return
                daily.draft = "Edited elsewhere"
                daily.save(false)
                attempts = 0
                step++
                return
            }
            if (step === 6) {
                if (!daily.conflict && attempts++ < 30) return
                if (!check(daily.conflict && daily.draft === "Edited elsewhere", "daily conflict keeps the draft")) return
                daily.useMarksCopy()
                if (!check(daily.draft === "Changed in Marks" && !daily.dirty && !daily.conflict, "daily conflict takes the Marks copy")) return
                panel.go("contour")
                contour.useFolder(Quickshell.env("NITOREL_FIXTURE_CONTOUR"))
                attempts = 0
                step++
                return
            }
            if (step === 7) {
                if (!contour.board && attempts++ < 30) return
                if (!check(contour.boards.length === 1 && contour.board.nodes.length === 2 && contour.board.edges.length === 1, "Contour board compiled: " + contour.detail) ||
                    !check(contour.board.markdown.includes("Sign in → Valid?"), "Contour Markdown context")) return
                panel.go("marks")
                if (!check(library.visible && !marks.visible, "Marks page shows the library")) return
                attempts = 0
                step++
                return
            }
            if (step === 8) {
                if (!(library.loaded && library.selected) && attempts++ < 30) return
                if (!check(library.views.length === 6 && library.collectionRows.length === 2 && library.collectionRows[1].depth === 1, "library views and collection tree") ||
                    !check(library.selected.id === library.items[0].id && !library.dirty, "first bookmark selected")) return
                library.change(library.selected, { favorite: !library.selected.favorite, note: "Library note", tags: ["pkm"], collection: "c2" })
                attempts = 0
                step++
                return
            }
            if (step === 9) {
                if (!(library.selected && library.selected.note === "Library note") && attempts++ < 30) return
                if (!check(library.selected.collectionId === "c2" && library.selected.tags[0] === "pkm" && !library.dirty, "content edits saved: " + library.detail)) return
                library.choose("all", "", "pkm")
                attempts = 0
                step++
                return
            }
            if (step === 10) {
                if (!(library.loaded && library.tag === "pkm") && attempts++ < 30) return
                if (!check(library.items.length === 1 && library.items[0].note === "Library note", "tag filter lists the edited bookmark")) return
                library.choose("inbox", "", "")
                panel.go("home")
                attempts = 0
                step++
                return
            }
            if (step === 11) {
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
            if (step === 12) {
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
            if (step === 13) {
                if (!(dump.loaded && dump.loadedList === "Work" && !dump.reading) && attempts++ < 30) return
                if (!check(dump.selectedList === "Work" && dump.notes[0].id === "w1", "rapid list switch settles on latest list")) return
                dump.draft = "Smoke capture"
                dump.submit()
                attempts = 0
                step++
                return
            }
            if (step === 14) {
                if (!dump.notes.some(note => note.id === "new") && attempts++ < 30) return
                if (!check(dump.selectedList === "Work" && dump.notes[0].id === "new", "Dump list refreshed after capture: " + dump.detail) ||
                    !check(dump.draft === "", "Dump draft cleared after acknowledged save") ||
                    !check(habit.habits.length === 1 && !habit.busy, "Habit loaded before check-in")) return
                habit.change(habit.habits[0], 20)
                attempts = 0
                step++
                return
            }
            if (step === 15) {
                if (!(habit.habits[0]?.complete === true) && attempts++ < 30) return
                if (!check(habit.habits[0].complete === true && habit.doneCount === 1, "Habit check-in acknowledged and refreshed: " + habit.detail)) return
                dump.selectList("")
                panel.go(Quickshell.env("NITOREL_SCREENSHOT_ROUTE") || "home")
                attempts = 0
                step++
                return
            }
            // Let the chosen page load and lay out before the screenshot.
            if (attempts++ < 12) return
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
