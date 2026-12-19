import XCTest
@testable import MindStorm

/// Oglinda lui app/src/test/java/tf/trom/mindstorm/TaskTest.kt (17 teste): sarcini, repetare, interogări, agendă, planul zilei, note periodice, calendar, jurnal.
final class TaskTests: XCTestCase {
    private let today = "2026-12-19"
    private let one = "one #x"   // descrierea păstrează etichetele

    private func vault() -> Vault {
        let v = Vault()
        v.put("A.md", "# A\n\n- [ ] one 📅 2026-12-18 ⏫ #x\n- [x] two ✅ 2026-12-10\n- [ ] three 📅 2026-12-25 🔼\n- [ ] four\n")
        v.put("B.md", "## Sec\n- [ ] five 📅 2026-12-19\n- [-] six\n")
        return v
    }

    private func ctx(_ text: String, _ s: Int = 0, _ e: Int? = nil, v: Vault = Vault(), path: String? = "N.md", opts: Options = Options()) -> Ctx {
        Ctx(vault: v, path: path, text: text, s: s, e: e ?? s, today: today, time: "09:30", lang: "en", opts: opts)
    }

    private func edited(_ o: Out, file: StaticString = #filePath, line: UInt = #line) -> String {
        if case .edit(let t, _, _) = o { return t }
        XCTFail("expected Edit, got \(o)", file: file, line: line)
        return ""
    }

    private func isFail(_ o: Out) -> Bool { if case .fail = o { return true }; return false }

    private func descs(_ v: Vault, _ q: String) throws -> [String] {
        try TaskQuery.run(v, TaskQuery.parse(q, today), today).flatMap { $0.1 }.map { $0.desc }
    }

    private func items(_ b: RB) -> [RItem]? { if case .l(let x) = b { return x }; return nil }
    private func isList(_ b: RB) -> Bool { items(b) != nil }
    private func isBoard(_ b: RB) -> Bool { if case .board = b { return true }; return false }
    private func isHeading(_ b: RB) -> Bool { if case .h = b { return true }; return false }
    private func headText(_ b: RB) -> String? { if case .h(let t) = b { return t }; return nil }
    private func monoText(_ b: RB) -> String? { if case .mono(let t) = b { return t }; return nil }

    private func assertPeriodic(_ p: (PKind, String)?, _ k: PKind, _ d: String, file: StaticString = #filePath, line: UInt = #line) {
        guard let x = p else { XCTFail("expected \(k) \(d), got nil", file: file, line: line); return }
        XCTAssertTrue(x.0 == k, "kind", file: file, line: line)
        XCTAssertEqual(x.1, d, file: file, line: line)
    }

    private func assertPair(_ p: (Int, Int), _ a: Int, _ b: Int, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(p.0, a, file: file, line: line)
        XCTAssertEqual(p.1, b, file: file, line: line)
    }

    private func assertTriple(_ p: (Int, Int, String)?, _ a: Int, _ b: Int, _ s: String, file: StaticString = #filePath, line: UInt = #line) {
        guard let x = p else { XCTFail("expected triple, got nil", file: file, line: line); return }
        XCTAssertEqual(x.0, a, file: file, line: line)
        XCTAssertEqual(x.1, b, file: file, line: line)
        XCTAssertEqual(x.2, s, file: file, line: line)
    }

    func testParseTask() {
        let t = TaskParse.parse("N.md", 3, "  - [ ] Write report #work 📅 2026-12-31 ⏳ 2026-12-28 🛫 2026-12-20 ⏫ 🔁 every week ➕ 2026-12-01 ^abc", "Sec")!
        XCTAssertEqual("  ", t.indent)
        XCTAssertEqual(" ", t.status)
        XCTAssertEqual("Write report #work", t.desc)
        XCTAssertEqual("2026-12-31", t.due)
        XCTAssertEqual("2026-12-28", t.scheduled)
        XCTAssertEqual("2026-12-20", t.start)
        XCTAssertEqual("2026-12-01", t.created)
        XCTAssertEqual(1, t.pri)
        XCTAssertEqual("every week", t.recur)
        XCTAssertEqual(["work"], t.tags)
        XCTAssertEqual("Sec", t.heading)
        XCTAssertTrue(t.isOpen)

        let d = TaskParse.parse("N.md", 0, "- [x] Pay [due:: 2026-12-05] [completion:: 2026-12-04] [priority:: high]", "")!
        XCTAssertEqual("Pay", d.desc)
        XCTAssertEqual("2026-12-05", d.due)
        XCTAssertEqual("2026-12-04", d.done)
        XCTAssertEqual(1, d.pri)
        XCTAssertTrue(d.isDone)

        let i = TaskParse.parse("N.md", 0, "- [/] Build 🆔 a1 ⛔ b2, c3 🔽", "")!
        XCTAssertEqual("a1", i.id)
        XCTAssertEqual(["b2", "c3"], i.depends)
        XCTAssertEqual(4, i.pri)
        XCTAssertEqual("IN_PROGRESS", i.type)
        XCTAssertEqual("Build", i.desc)
        XCTAssertNil(TaskParse.parse("N.md", 0, "just text", ""))
    }

    func testEditFields() {
        XCTAssertEqual("- [ ] A 📅 2026-12-20", TaskEdit.setDate("- [ ] A", "due", "2026-12-20"))
        XCTAssertEqual("- [ ] A 📅 2026-12-25 ⏫", TaskEdit.setDate("- [ ] A 📅 2026-12-20 ⏫", "due", "2026-12-25"))
        XCTAssertEqual("- [ ] A ⏫", TaskEdit.setDate("- [ ] A 📅 2026-12-20 ⏫", "due", nil))
        XCTAssertEqual("- [ ] A 📅 2026-12-20 ^id1", TaskEdit.setDate("- [ ] A ^id1", "due", "2026-12-20"))
        XCTAssertEqual("- [ ] A [due:: 2026-02-02]", TaskEdit.setDate("- [ ] A [due:: 2026-01-01]", "due", "2026-02-02"))
        XCTAssertEqual("- [ ] A", TaskEdit.setDate("- [ ] A", "due", nil))
        XCTAssertEqual("- [ ] A 🔺", TaskEdit.setPriority("- [ ] A", 0))
        XCTAssertEqual("- [ ] A ⏬", TaskEdit.setPriority("- [ ] A ⏫", 5))
        XCTAssertEqual("- [ ] A", TaskEdit.setPriority("- [ ] A ⏫", 3))
        XCTAssertEqual("- [ ] A 🔁 every day", TaskEdit.setRecur("- [ ] A", "every day"))
        XCTAssertEqual("- [ ] A 🔁 every week 📅 2026-12-20", TaskEdit.setRecur("- [ ] A 🔁 every day 📅 2026-12-20", "every week"))
        XCTAssertEqual("- [ ] A 📅 2026-12-20", TaskEdit.setRecur("- [ ] A 🔁 every day 📅 2026-12-20", nil))
        XCTAssertEqual("  - [/] A", TaskEdit.setStatus("  - [ ] A", "/"))
    }

    func testRecurrence() {
        XCTAssertEqual("2026-02-28", Recur.next(Recur.parse("every month")!, "2026-01-31"))
        XCTAssertEqual("2026-12-21", Recur.next(Recur.parse("every weekday")!, "2026-12-18"))
        XCTAssertEqual("2026-12-21", Recur.next(Recur.parse("every week on Monday, Friday")!, "2026-12-18"))
        XCTAssertEqual("2026-12-25", Recur.next(Recur.parse("every week on Monday, Friday")!, "2026-12-21"))
        XCTAssertEqual("2027-01-02", Recur.next(Recur.parse("every 2 weeks")!, today))
        XCTAssertEqual("2027-01-15", Recur.next(Recur.parse("every month on the 15th")!, today))
        XCTAssertEqual("2026-02-28", Recur.next(Recur.parse("every month on the last")!, "2026-01-15"))
        XCTAssertEqual("2027-12-19", Recur.next(Recur.parse("every year")!, today))
        XCTAssertEqual("2026-12-23", Recur.next(Recur.parse("every 4 days")!, today))
        XCTAssertEqual("2026-12-21", Recur.next(Recur.parse("every monday")!, today))
        XCTAssertEqual("2026-12-20", Recur.next(Recur.parse("daily")!, today))
        XCTAssertTrue(Recur.parse("every week when done")!.whenDone)
        XCTAssertNil(Recur.parse("every blue moon"))
        XCTAssertNil(Recur.parse("sometimes"))
    }

    func testToggle() {
        XCTAssertEqual(["- [x] A ✅ 2026-12-19"], TaskEdit.toggle("- [ ] A", today, true, true))
        XCTAssertEqual(["- [x] A"], TaskEdit.toggle("- [ ] A", today, false, true))
        XCTAssertEqual(["- [ ] A"], TaskEdit.toggle("- [x] A ✅ 2026-12-19", today, true, true))
        XCTAssertEqual(
            ["- [x] Water 🔁 every week 📅 2026-12-19 ✅ 2026-12-19", "- [ ] Water 🔁 every week 📅 2026-12-26"],
            TaskEdit.toggle("- [ ] Water 🔁 every week 📅 2026-12-19", today, true, true)
        )
        XCTAssertEqual(1, TaskEdit.toggle("- [ ] Water 🔁 every week 📅 2026-12-19", today, true, false).count)
        XCTAssertEqual("- [ ] A 🔁 every day 📅 2026-12-20", TaskEdit.toggle("- [ ] A 🔁 every day", today, true, true)[1])
        XCTAssertEqual("- [ ] A 🔁 every week when done 📅 2026-12-26", TaskEdit.toggle("- [ ] A 🔁 every week when done 📅 2026-12-01", today, true, true)[1])
        XCTAssertEqual(1, TaskEdit.toggle("- [ ] A 🔁 every blue moon", today, true, true).count)
    }

    func testQueries() throws {
        let v = vault()
        XCTAssertEqual([one], try descs(v, "not done; due before today"))
        XCTAssertEqual([one], try descs(v, "overdue"))
        XCTAssertEqual(["five"], try descs(v, "due today"))
        XCTAssertEqual([one, "five"], try descs(v, "due this week; not done"))
        XCTAssertEqual(["four", "six"], try descs(v, "no due date; not done"))
        XCTAssertEqual([one], try descs(v, "priority is high"))
        XCTAssertEqual([one, "three"], try descs(v, "priority above none"))
        XCTAssertEqual(["five", "six"], try descs(v, "path includes B"))
        XCTAssertEqual([one], try descs(v, "tag includes #x"))
        XCTAssertEqual(["three"], try descs(v, "description includes thr"))
        XCTAssertEqual(["five", "six"], try descs(v, "heading includes sec"))
        XCTAssertEqual(["six"], try descs(v, "status.type is CANCELLED"))
        XCTAssertEqual(["three"], try descs(v, "due after today; not done"))
        XCTAssertEqual([one], try descs(v, "due on or before 2026-12-18"))
        XCTAssertEqual([one, "five"], try descs(v, "due today OR due before today; not done"))
        XCTAssertEqual([one, "five", "three"], try descs(v, "has due date\nnot done\nsort by due"))
        XCTAssertEqual(["three", "five", one], try descs(v, "has due date; not done; sort by due reverse"))
        XCTAssertEqual([one, "five"], try descs(v, "has due date; not done; sort by due; limit 2"))
        XCTAssertEqual([one, "three"], try descs(v, "path includes A; not done; has due date"))
        XCTAssertEqual([one, "two", "three", "four", "five", "six"], try descs(v, ""))
        XCTAssertEqual(["two"], try descs(v, "done"))
        XCTAssertEqual(["three", "five", one], try descs(v, "due in 2026-12-18 2026-12-30; not done; sort by due reverse"))
        XCTAssertEqual("frobnicate", try TaskQuery.parse("frobnicate", today).error)
        let g = TaskQuery.run(v, try TaskQuery.parse("group by path; not done", today), today)
        XCTAssertEqual(["A.md", "B.md"], g.map { $0.0 })
        XCTAssertEqual([3, 2], g.map { $0.1.count })   // „six” e anulată, deci nu e „done”
        let pr = TaskQuery.run(v, try TaskQuery.parse("not done; group by priority", today), today)
        XCTAssertEqual(["high", "medium", "none"], pr.map { $0.0 })
        let pd = TaskQuery.run(v, try TaskQuery.parse("not done; group by due", today), today)
        XCTAssertEqual(["2026-12-18", "2026-12-19", "2026-12-25", ""], pd.map { $0.0 })
    }

    func testAgenda() throws {
        let v = vault()
        let b = TaskView.buckets(v, today)
        XCTAssertEqual(["@t_overdue", "@t_today", "@t_tomorrow", "@t_next7", "@t_later", "@t_undated"], b.map { $0.0 })
        XCTAssertEqual([[one], ["five"], [], ["three"], [], ["four"]], b.map { x in x.1.map { $0.desc } })
        let r = TaskView.agenda(v, today)
        XCTAssertEqual("@c_agenda", r.title)
        XCTAssertTrue(r.blocks.contains { isList($0) })
        let board = TaskView.board(v, today)
        XCTAssertTrue(isBoard(board.blocks[0]))
        let q = try TaskView.query(v, "not done; sort by due", today, Act(cmd: "tasks_query"))
        let first = items(q.blocks.first { isList($0) }!)![0]
        XCTAssertEqual("act_task_toggle", first.act!.cmd)
        XCTAssertEqual("A.md", first.path)
        XCTAssertEqual("tasks_query", first.act!.args["re"])
    }

    func testToggleFromReport() {
        let v = vault()
        let line = "- [ ] three 📅 2026-12-25 🔼"
        let ok = Commands.run("act_task_toggle", ctx("", v: v, path: nil), ["path": "A.md", "line": "4", "text": line, "re": "agenda"])
        guard case .put(let write, _, _, _, _, let then) = ok else { XCTFail("expected Put"); return }
        XCTAssertEqual("A.md", write[0].0)
        XCTAssertTrue(write[0].1.contains("- [x] three 📅 2026-12-25 🔼 ✅ 2026-12-19"))
        XCTAssertEqual("agenda", then!.cmd)
        // numărul liniei s-a mutat între timp: se găsește după text
        let moved = Commands.run("act_task_toggle", ctx("", v: v, path: nil), ["path": "A.md", "line": "9", "text": line])
        guard case .put(_, _, _, _, _, let then2) = moved else { XCTFail("expected Put"); return }
        XCTAssertNil(then2)
        XCTAssertTrue(isFail(Commands.run("act_task_toggle", ctx("", v: v, path: nil), ["path": "A.md", "line": "4", "text": "- [ ] nope"])))
        XCTAssertTrue(Commands.available(Options(), hasNote: false).allSatisfy { !$0.id.hasPrefix("act_") })
    }

    func testTaskCommands() {
        let t = "- [ ] A\n- [ ] B\n"
        XCTAssertEqual("- [x] A ✅ 2026-12-19\n- [ ] B\n", edited(Commands.run("task_toggle", ctx(t, 2), [:])))
        XCTAssertEqual("- [x] A ✅ 2026-12-19\n- [x] B ✅ 2026-12-19\n", edited(Commands.run("task_toggle", ctx(t, 0, t.count), [:])))
        XCTAssertEqual("- [ ] plain\n", edited(Commands.run("task_toggle", ctx("plain\n", 2), [:])))
        XCTAssertEqual("- [ ] item\n", edited(Commands.run("task_toggle", ctx("- item\n", 2), [:])))
        let noDate = Options()
        noDate.set("task_done_date", false)
        XCTAssertEqual("- [x] A\n- [ ] B\n", edited(Commands.run("task_toggle", ctx(t, 0, opts: noDate), [:])))
        XCTAssertEqual("- [ ] A 📅 2026-12-20\n- [ ] B\n", edited(Commands.run("task_due", ctx(t, 1), ["when": "tomorrow"])))
        XCTAssertEqual("- [ ] A ⏳ 2026-12-26\n- [ ] B\n", edited(Commands.run("task_scheduled", ctx(t, 1), ["when": "+1w"])))
        XCTAssertEqual("- [ ] A\n- [ ] B\n", edited(Commands.run("task_due", ctx("- [ ] A 📅 2026-12-20\n- [ ] B\n", 1), ["when": ""])))
        XCTAssertTrue(isFail(Commands.run("task_due", ctx(t, 1), ["when": "whenever"])))
        XCTAssertEqual("- [ ] A 🔺\n- [ ] B\n", edited(Commands.run("task_priority", ctx(t, 1), ["level": "highest"])))
        XCTAssertEqual("- [ ] A ⏫\n- [ ] B\n", edited(Commands.run("task_priority_up", ctx("- [ ] A 🔼\n- [ ] B\n", 1), [:])))
        XCTAssertEqual("- [ ] A 🔁 every week\n- [ ] B\n", edited(Commands.run("task_recur", ctx(t, 1), ["rule": "every week"])))
        XCTAssertTrue(isFail(Commands.run("task_recur", ctx(t, 1), ["rule": "every blue moon"])))
        XCTAssertEqual("- [/] A\n- [ ] B\n", edited(Commands.run("task_status", ctx(t, 1), ["status": "doing"])))
        XCTAssertEqual("- [-] A ❌ 2026-12-19\n- [ ] B\n", edited(Commands.run("task_cancel", ctx(t, 1), [:])))
        XCTAssertEqual("- [ ] A\n- [ ] B\n", edited(Commands.run("task_cancel", ctx("- [-] A ❌ 2026-12-19\n- [ ] B\n", 1), [:])))
        XCTAssertEqual("- [x] A ✅ 2026-12-19\n- [ ] B\n", edited(Commands.run("task_status", ctx(t, 1), ["status": "done"])))
        XCTAssertTrue(isFail(Commands.run("task_due", ctx("no task\n", 1), ["when": "today"])))
    }

    func testLogseqStyle() {
        XCTAssertEqual("- TODO item\n", edited(Commands.run("todo_cycle", ctx("- item\n", 2), ["flow": "todo"])))
        XCTAssertEqual("- DOING item\n", edited(Commands.run("todo_cycle", ctx("- TODO item\n", 2), ["flow": "todo"])))
        XCTAssertEqual("- DONE item\n", edited(Commands.run("todo_cycle", ctx("- DOING item\n", 2), ["flow": "todo"])))
        XCTAssertEqual("- item\n", edited(Commands.run("todo_cycle", ctx("- DONE item\n", 2), ["flow": "todo"])))
        XCTAssertEqual("- LATER item\n", edited(Commands.run("todo_cycle", ctx("- item\n", 2), ["flow": "later"])))
        XCTAssertEqual("- NOW item\n", edited(Commands.run("todo_cycle", ctx("- LATER item\n", 2), ["flow": "later"])))
        XCTAssertEqual("- WAITING item\n", edited(Commands.run("todo_set", ctx("- item\n", 2), ["state": "WAITING"])))
        XCTAssertEqual("item\n", edited(Commands.run("todo_set", ctx("TODO item\n", 2), ["state": "none"])))
        XCTAssertEqual("- TODO [#A] item\n", edited(Commands.run("todo_priority", ctx("- TODO item\n", 2), ["level": "A"])))
        XCTAssertEqual("- TODO [#B] item\n", edited(Commands.run("todo_priority", ctx("- TODO [#A] item\n", 2), ["level": "B"])))
        XCTAssertEqual("- TODO item\n", edited(Commands.run("todo_priority", ctx("- TODO [#A] item\n", 2), ["level": "none"])))
        XCTAssertEqual("- TODO x\n  SCHEDULED: <2026-12-19 Sat>\n", edited(Commands.run("org_scheduled", ctx("- TODO x\n", 2), ["when": "today"])))
        XCTAssertEqual("- TODO x\n  SCHEDULED: <2026-12-20 Sun>\n", edited(Commands.run("org_scheduled", ctx("- TODO x\n  SCHEDULED: <2026-12-19 Sat>\n", 2), ["when": "tomorrow"])))
        XCTAssertEqual("- TODO x\n  DEADLINE: <2026-12-26 Sat>\n", edited(Commands.run("org_deadline", ctx("- TODO x\n", 2), ["when": "+1w"])))
    }

    func testArchiveAndSort() {
        XCTAssertEqual("- [ ] b\n\n## Archive\n\n- [x] a\n  - note\n", CmdTasks.archive("- [x] a\n  - note\n- [ ] b\n"))
        XCTAssertEqual("- [ ] b\n\n## Archive\n\n- [x] old\n- [-] a\n", CmdTasks.archive("- [-] a\n- [ ] b\n\n## Archive\n\n- [x] old\n"))
        XCTAssertNil(CmdTasks.archive("- [ ] only\n"))
        let t = "- [ ] b 📅 2026-12-20\n- [ ] a 📅 2026-12-18\n  - child of a\n- [ ] c\n"
        XCTAssertEqual("- [ ] a 📅 2026-12-18\n  - child of a\n- [ ] b 📅 2026-12-20\n- [ ] c\n", edited(Commands.run("tasks_sort", ctx(t, 3), ["by": "due"])))
        let p = "- [ ] low 🔽\n- [ ] top 🔺\n"
        XCTAssertEqual("- [ ] top 🔺\n- [ ] low 🔽\n", edited(Commands.run("tasks_sort", ctx(p, 0, p.count - 1), ["by": "priority"])))
        XCTAssertTrue(isFail(Commands.run("tasks_sort", ctx("text\n", 1), ["by": "due"])))
    }

    func testDayPlan() {
        assertTriple(DayPlan.parse("09:00 - 10:30 Write"), 540, 630, "Write")
        assertTriple(DayPlan.parse("9:05 Call"), 545, -1, "Call")
        XCTAssertNil(DayPlan.parse("Call at 9"))
        XCTAssertEqual("- [ ] 09:30 - 10:30 Go", DayPlan.shift("- [ ] 09:00 - 10:00 Go", 30))
        XCTAssertEqual("- [ ] 23:45 x", DayPlan.shift("- [ ] 00:15 x", -30))
        XCTAssertEqual("- [ ] 14:00 - 14:45 ", edited(Commands.run("plan_insert", ctx("", 0), ["start": "14:00", "minutes": "45"])))
        XCTAssertEqual("- [ ] 09:30 - 10:00 ", edited(Commands.run("plan_insert", ctx("", 0), [:])))
        XCTAssertTrue(isFail(Commands.run("plan_insert", ctx("", 0), ["start": "x"])))
        XCTAssertEqual("- [ ] 09:15 A\n- [ ] free\n", edited(Commands.run("plan_shift", ctx("- [ ] 09:00 A\n- [ ] free\n", 0), ["minutes": "15"])))
        let v = Vault()
        v.put("Daily/2026-12-19.md", "# d\n- [ ] 10:00 - 11:00 B\n- [ ] 09:00 A\n- [ ] free\n")
        let r = DayPlan.view(v, today)
        let its = items(r.blocks[1])!.map { $0.text }
        XCTAssertEqual(["☐ 09:00  A", "☐ 10:00–11:00  B"], its)
        XCTAssertEqual(1, items(r.blocks[3])!.count)
        XCTAssertEqual("@c_plan_view", r.title)
    }

    func testPeriodicNames() {
        XCTAssertEqual("Daily/2026-12-19.md", Periodic.path(.day, today))
        XCTAssertEqual("Weekly/2026-W51.md", Periodic.path(.week, today))
        XCTAssertEqual("Monthly/2026-12.md", Periodic.path(.month, today))
        XCTAssertEqual("Quarterly/2026-Q4.md", Periodic.path(.quarter, today))
        XCTAssertEqual("Yearly/2026.md", Periodic.path(.year, today))
        assertPeriodic(Periodic.parse("Weekly/2026-W51.md"), .week, "2026-12-14")
        assertPeriodic(Periodic.parse("2027-W01.md"), .week, "2027-01-04")
        assertPeriodic(Periodic.parse("2026-W53.md"), .week, "2026-12-28")
        assertPeriodic(Periodic.parse("2026-Q4"), .quarter, "2026-10-01")
        assertPeriodic(Periodic.parse("Monthly/2026-12.md"), .month, "2026-12-01")
        assertPeriodic(Periodic.parse("Yearly/2026.md"), .year, "2026-01-01")
        assertPeriodic(Periodic.parse("Daily/2026-12-19.md"), .day, today)
        XCTAssertNil(Periodic.parse("Notes/x.md"))
        XCTAssertNil(Periodic.parse("2026-13.md"))
        XCTAssertNil(Periodic.parse("2026-02-30.md"))
        XCTAssertEqual("2026-12-20", Periodic.neighbor(.day, today, 1))
        XCTAssertEqual("2026-12-07", Periodic.neighbor(.week, today, -1))
        XCTAssertEqual("2027-01-01", Periodic.neighbor(.month, today, 1))
        XCTAssertEqual("2027-01-01", Periodic.neighbor(.quarter, today, 1))
        XCTAssertEqual("2025-01-01", Periodic.neighbor(.year, today, -1))
        XCTAssertEqual("2026-10-01", Periodic.start(.quarter, today))
        XCTAssertEqual("2026-12-31", Periodic.end(.quarter, today))
        XCTAssertEqual("2026-12-20", Periodic.end(.week, today))
    }

    func testPeriodicNotes() {
        let v = Vault()
        let (p, text) = Periodic.ensure(v, .day, today, "09:30", "en")
        XCTAssertEqual("Daily/2026-12-19.md", p)
        XCTAssertTrue(text!.hasPrefix("# 2026-12-19\n"))
        v.put(p, text!)
        XCTAssertNil(Periodic.ensure(v, .day, today, "09:30", "en").1)
        let w = Periodic.ensure(v, .week, today, "09:30", "en").1!
        XCTAssertTrue(w.contains("[[2026-W50]] · [[2026-W52]]"))
        XCTAssertTrue(w.contains("- [[2026-12-14]]") && w.contains("- [[2026-12-20]]"))
        v.put("Templates/Weekly.md", "# {{title}}\n{{date:YYYY-MM-DD}}\n")
        XCTAssertEqual("# 2026-W51\n2026-12-14\n", Periodic.ensure(v, .week, today, "09:30", "en").1)

        let c = ctx("", v: v, path: nil)
        guard case .put(let write, _, _, let open, _, _) = Commands.run("daily_open", c, ["when": "yesterday"]) else { XCTFail("expected Put"); return }
        XCTAssertEqual("Daily/2026-12-18.md", open)
        XCTAssertEqual("Daily/2026-12-18.md", write[0].0)
        guard case .put(let write2, _, _, let open2, _, _) = Commands.run("daily_open", c, ["when": "today"]) else { XCTFail("expected Put"); return }
        XCTAssertEqual("Daily/2026-12-19.md", open2)
        XCTAssertTrue(write2.isEmpty)
        guard case .put(_, _, _, let open3, _, _) = Commands.run("weekly_open", c, [:]) else { XCTFail("expected Put"); return }
        XCTAssertEqual("Weekly/2026-W51.md", open3)
        guard case .put(_, _, _, let open4, _, _) = Commands.run("yearly_open", c, [:]) else { XCTFail("expected Put"); return }
        XCTAssertEqual("Yearly/2026.md", open4)
        XCTAssertTrue(isFail(Commands.run("daily_open", c, ["when": "never"])))

        let n = ctx("", v: v, path: "Daily/2026-12-19.md")
        guard case .put(_, _, _, let o1, _, _) = Commands.run("periodic_prev", n, [:]) else { XCTFail("expected Put"); return }
        XCTAssertEqual("Daily/2026-12-18.md", o1)
        guard case .put(_, _, _, let o2, _, _) = Commands.run("periodic_next", n, [:]) else { XCTFail("expected Put"); return }
        XCTAssertEqual("Daily/2026-12-20.md", o2)
        guard case .put(_, _, _, let o3, _, _) = Commands.run("periodic_up", n, [:]) else { XCTFail("expected Put"); return }
        XCTAssertEqual("Weekly/2026-W51.md", o3)
        XCTAssertTrue(isFail(Commands.run("periodic_prev", ctx("", v: v, path: "Other.md"), [:])))
        XCTAssertTrue(isFail(Commands.run("periodic_up", ctx("", v: v, path: "Yearly/2026.md"), [:])))
    }

    func testCalendar() {
        let v = vault()
        v.put("Daily/2026-12-19.md", "# d\n\nhello there\n")
        XCTAssertEqual("2027-01-01", Periodic.month("next month", today))
        XCTAssertEqual("2026-03-01", Periodic.month("2026-03", today))
        XCTAssertEqual("2026-12-01", Periodic.month("", today))
        XCTAssertNil(Periodic.month("garbage", today))
        let r = Periodic.calendar(v, "2026-12-01", today)
        var grids: [(head: [String], cells: [RCell])] = []
        for b in r.blocks { if case .grid(let h, let c) = b { grids.append((h, c)) } }
        let g = grids[0]
        XCTAssertEqual(7, g.head.count)
        XCTAssertEqual(1 + 31, g.cells.count)
        let c19 = g.cells[1 + 18]
        XCTAssertEqual("[19]", c19.label)
        XCTAssertEqual("Daily/2026-12-19.md", c19.path)
        XCTAssertEqual(1, c19.count)
        XCTAssertNil(c19.act)
        let c20 = g.cells[1 + 19]
        XCTAssertNil(c20.path)
        XCTAssertEqual("daily_open", c20.act!.cmd)
        XCTAssertEqual("2026-12-20", c20.act!.args["when"])
        XCTAssertEqual("@t_my|@t_m12|2026", headText(r.blocks[0]))
        let out = Commands.run("calendar", ctx("", v: v, path: nil), ["month": "next month"])
        if case .show = out {} else { XCTFail("expected Show") }
        XCTAssertTrue(isFail(Commands.run("calendar", ctx("", v: v, path: nil), ["month": "zzz"])))
    }

    func testJournal() {
        let v = Vault()
        v.put("Daily/2025-12-19.md", "# 2025-12-19\n\nlast year\n")
        v.put("Daily/2024-12-19.md", "# 2024-12-19\n\ntwo years ago\n")
        v.put("Daily/2026-12-17.md", "# 2026-12-17\n\nwrote a lot of text here today\n")
        v.put("Daily/2026-12-18.md", "# 2026-12-18\n\nmore text\n")
        v.put("Daily/2026-12-19.md", "# 2026-12-19\n\nand more\n")
        v.put("Daily/2026-12-01.md", "# 2026-12-01\n\n## Tasks\n\n- [ ] \n")
        v.put("Idea.md", "---\ncreated: 2023-12-19\n---\nx")
        let r = Periodic.onThisDay(v, today)
        let its = items(r.blocks[1])!
        XCTAssertEqual(["2025-12-19", "2024-12-19", "Idea"], its.map { $0.text })
        XCTAssertEqual("last year", its[0].sub)
        assertPair(Periodic.streaks(v, today), 3, 3)
        assertPair(Periodic.streaks(v, "2026-12-20"), 3, 3)   // ieri a scris, azi încă nu: seria continuă
        assertPair(Periodic.streaks(v, "2026-12-30"), 0, 3)
        let h = Periodic.heatmap(v, today)
        let rows = monoText(h.blocks[0])!.components(separatedBy: "\n")
        XCTAssertEqual(7, rows.count)
        XCTAssertTrue(rows.allSatisfy { $0.count == 26 })
        XCTAssertEqual("@t_streak|3|3", headText(h.blocks[1]))
        let f = Periodic.feed(v, 2)
        XCTAssertEqual(["2026-12-19", "2026-12-18"], items(f.blocks[0])!.map { $0.text })
        XCTAssertEqual("and more", items(f.blocks[0])![0].sub)
        XCTAssertTrue(isHeading(Periodic.feed(Vault(), 5).blocks[0]))
    }

    func testDateLinks() {
        let t = "see next friday ok"
        XCTAssertEqual("see [[2026-12-25|next friday]] ok", edited(Commands.run("date_link", ctx(t, 4, 15), [:])))
        XCTAssertEqual("on [[2026-12-31]]", edited(Commands.run("date_link", ctx("on 2026-12-31", 3, 13), [:])))
        XCTAssertTrue(isFail(Commands.run("date_link", ctx(t, 4), [:])))
        XCTAssertTrue(isFail(Commands.run("date_link", ctx(t, 0, 3), [:])))
    }

    func testRegistry() {
        let ids = Commands.all.map { $0.id }
        XCTAssertEqual(ids.count, Set(ids).count)
        for c in Commands.all { XCTAssertNotNil(Opts.byId[c.opt], "opțiune lipsă pentru \(c.id): \(c.opt)") }
        let oids = Opts.all.map { $0.id }
        XCTAssertEqual(oids.count, Set(oids).count)
        for o in Opts.all { XCTAssertTrue(Opts.groups.contains(o.group), "grupă necunoscută \(o.group)") }
        let off = Options()
        off.set("task_dates", false)
        XCTAssertFalse(Commands.available(off, hasNote: true).contains { $0.id == "task_due" })
        XCTAssertTrue(Commands.available(Options(), hasNote: true).contains { $0.id == "task_due" })
        XCTAssertTrue(Commands.available(Options(), hasNote: false).allSatisfy { !$0.needsNote })
        XCTAssertTrue(Commands.all.count > 100)
    }
}

/// Nuanțe ale portului Swift, cu valori luate dintr-o rulare Kotlin (JDK 21) pe aceleași intrări:
/// regex Java vs ICU, poziția cursorului (UTF-16 în Kotlin, caractere aici), Int pe 32 de biți, CRLF, cuvinte din notele zilnice.
final class TaskPortTests: XCTestCase {
    private let today = "2026-12-19"

    private func ctx(_ text: String, _ s: Int, _ e: Int, path: String? = "N.md") -> Ctx {
        Ctx(vault: Vault(), path: path, text: text, s: s, e: e, today: today, time: "09:30", lang: "en", opts: Options())
    }

    private func match(_ v: Vault, _ rx: String, _ flags: String = "") throws -> [String] {
        let q = try TaskQuery.parse("description regex matches /" + rx + "/" + flags, today)
        return TaskQuery.run(v, q, today).flatMap { $0.1 }.map { $0.desc }
    }

    private func edit(_ o: Out) -> (String, Int, Int)? {
        if case .edit(let t, let s, let e) = o { return (t, s, e) }
        return nil
    }

    private func assertEdit(_ o: Out, _ t: String, _ s: Int, _ e: Int, file: StaticString = #filePath, line: UInt = #line) {
        guard let x = edit(o) else { XCTFail("expected Edit, got \(o)", file: file, line: line); return }
        XCTAssertEqual(x.0, t, file: file, line: line)
        XCTAssertEqual(x.1, s, "start", file: file, line: line)
        XCTAssertEqual(x.2, e, "end", file: file, line: line)
    }

    func testJavaRegexSemantics() throws {
        let v = Vault()
        v.put("R.md", "- [ ] café au lait\n- [ ] x\u{a0}y\n- [ ] naïve plan\n- [ ] A.B\n- [ ] a+b\n- [ ] {brace}\n- [ ] word1 word2\n- [ ] ab\n")
        XCTAssertEqual(try match(v, #"\bcafé\b"#), [])                                   // \b e ASCII în JDK 21
        XCTAssertEqual(try match(v, #"\bé"#), ["café au lait"])
        XCTAssertEqual(try match(v, #"\Bé"#), [])
        XCTAssertEqual(try match(v, #"\w+é"#), ["café au lait"])
        XCTAssertEqual(try match(v, #"x\sy"#), [])                                       // \s nu include NBSP
        XCTAssertEqual(try match(v, #"[^\s]+\s[^\s]+"#), ["café au lait", "naïve plan", "word1 word2"])
        XCTAssertEqual(try match(v, #"[[:alpha:]]"#), ["café au lait", "naïve plan", "a+b", "{brace}", "ab"])   // în Java: mulțimea ":alph"
        XCTAssertEqual(try match(v, #"\p{Alpha}+é"#), ["café au lait"])
        XCTAssertEqual(try match(v, "}"), ["{brace}"])
        XCTAssertEqual(try match(v, #"\bword\d\b"#), ["word1 word2"])
        XCTAssertEqual(try match(v, #"a.b"#), ["a+b"])
        XCTAssertEqual(try match(v, "").count, 8)                                        // regexul gol potrivește tot
        XCTAssertEqual(try match(v, "É", "i"), ["café au lait"])
        XCTAssertEqual(try match(v, "CAFÉ", "i"), ["café au lait"])
        XCTAssertEqual(try TaskQuery.parse("description regex matches /(/", today).error, "description regex matches /(/")
    }

    func testKotlinQuirks() throws {
        // `limit` peste Int32: NumberFormatException ajunge în Fail cu mesajul Java
        if case .fail(let m) = Commands.run("tasks_query", ctx("", 0, 0, path: nil), ["q": "limit 99999999999"]) {
            XCTAssertEqual(m, "For input string: \"99999999999\"")
        } else { XCTFail("expected Fail") }
        XCTAssertThrowsError(try TaskQuery.parse("limit 99999999999", today))
        // `every <număr peste Int32> days` devine 1
        XCTAssertEqual(Recur.parse("every 99999999999 days")?.n, 1)
        // un rând CRLF nu e sarcină („.” nu potrivește \r)
        XCTAssertFalse(TaskParse.isTask("- [ ] a\r"))
        XCTAssertTrue(TaskParse.isTask("- [ ] a"))
        // Int pe 32 de biți: depășirea e ciclică
        XCTAssertEqual(DayPlan.shift("  * [x] 23:50 night", 2147483000), "  * [x] 10:54 night")
        XCTAssertEqual(DayPlan.shift("- [ ] 09:00 - 10:30 x", -2147483000), "- [ ] 17:40 - 19:10 x")
    }

    func testCaretLikeKotlin() {
        // emoji: coloana se numără în UTF-16, poziția iese în caractere
        assertEdit(Commands.run("task_priority", ctx("- [ ] 📅 x\n- [ ] ⏫ y 📅 2026-12-20\nz", 9, 9), ["level": "high"]),
                   "- [ ] 📅 x ⏫\n- [ ] ⏫ y 📅 2026-12-20\nz", 9, 9)
        assertEdit(Commands.run("task_priority", ctx("- [ ] a ⏫ b\n", 9, 9), ["level": "lowest"]), "- [ ] a ⏬ b\n", 9, 9)
        // „\r\n” e un singur caracter în Swift, dar două unități în Kotlin; rândurile cu \r nu sunt sarcini
        assertEdit(Commands.run("todo_set", ctx("a\r\n- [ ] b\r\nc\r\n", 3, 3), ["state": "TODO"]), "a\r\n- TODO - [ ] b\r\nc\r\n", 3, 3)
        assertEdit(Commands.run("task_toggle", ctx("# H\r\n- [ ] a\r\n- [ ] b\n", 5, 5), [:]), "# H\r\n- [ ] - [ ] a\r\n- [ ] b\n", 5, 5)
        assertEdit(Commands.run("plan_insert", ctx("a\r\nb\r\n", 0, 0), ["start": "09:30", "minutes": "30"]), "a\r\n- [ ] 09:30 - 10:00 \nb\r\n", 22, 22)
        assertEdit(Commands.run("plan_insert", ctx("x", 0, 0), ["start": "09:30", "minutes": "2147483647"]), "x\n- [ ] 09:30 - 07:21 ", 22, 22)
        assertEdit(Commands.run("plan_shift", ctx("- [ ] 23:50 night\n", 0, 0), ["minutes": "2147483000"]), "- [ ] 10:54 night\n", 0, 0)
    }

    func testHeatmapWordsLikeKotlin() {
        let v = Vault()
        v.put("Daily/2026-12-19.md", Array(repeating: "w", count: 60).joined(separator: "\u{a0}") + "\n")
        v.put("Daily/2026-12-18.md", Array(repeating: "w", count: 60).joined(separator: " ") + "\n")
        guard case .mono(let m)? = Periodic.heatmap(v, today).blocks.first else { return XCTFail("expected Mono") }
        let rows = m.components(separatedBy: "\n")
        XCTAssertEqual(rows.count, 7)
        XCTAssertEqual(rows[4].last, "▒")    // 60 de cuvinte separate prin spațiu
        XCTAssertEqual(rows[5].last, "░")    // NBSP nu desparte cuvintele: \s e ASCII în Kotlin
        XCTAssertEqual(rows[6].last, " ")    // ziua de mâine nu se colorează
    }
}
