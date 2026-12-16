package com.example.taskboard;

import java.time.LocalDate;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.concurrent.ConcurrentHashMap;
import java.util.concurrent.atomic.AtomicLong;
import org.springframework.stereotype.Component;

/**
 * The team's board: lists, tasks and members, kept in memory. A restart brings back the sample board: Taskboard is an example,
 * and its data is not what the stack protects. Roles are not stored here; they come from Keycloak in each token.
 */
@Component
public class Board {

    public record Task(long id, String list, String title, String assignee, LocalDate due, boolean done, int reminders) {
        Task complete() { return new Task(id, list, title, assignee, due, true, reminders); }
        Task reminded() { return new Task(id, list, title, assignee, due, done, reminders + 1); }
    }

    public static final List<String> LISTS = List.of("This week", "Next week", "Later");

    private final Map<Long, Task> tasks = new ConcurrentHashMap<>();
    private final List<String> members = new ArrayList<>(List.of("alice", "bob", "carol", "dave", "eve"));
    private final AtomicLong ids = new AtomicLong();

    public Board() {
        LocalDate today = LocalDate.now();
        add("This week", "Prepare the sprint review", "alice", today.plusDays(1));
        add("This week", "Fix the login redirect on mobile", "bob", today);
        add("Next week", "Write the release notes", "carol", today.plusDays(7));
        add("Later", "Plan the team offsite", "eve", today.plusDays(30));
    }

    public synchronized Task add(String list, String title, String assignee, LocalDate due) {
        if (!LISTS.contains(list)) throw new IllegalArgumentException("unknown list: " + list);
        if (title == null || title.isBlank() || title.length() > 200) throw new IllegalArgumentException("a title of 1 to 200 characters");
        long id = ids.incrementAndGet();
        Task t = new Task(id, list, title.strip(), assignee, due, false, 0);
        tasks.put(id, t);
        return t;
    }

    public Optional<Task> complete(long id) {
        return Optional.ofNullable(tasks.computeIfPresent(id, (k, t) -> t.complete()));
    }

    public Optional<Task> remind(long id) {
        return Optional.ofNullable(tasks.computeIfPresent(id, (k, t) -> t.reminded()));
    }

    public List<Task> all() {
        return tasks.values().stream().sorted(Comparator.comparing(Task::due).thenComparing(Task::id)).toList();
    }

    /** Open tasks due by the given day: what the reminder bot reminds people of. */
    public List<Task> dueBy(LocalDate day) {
        return all().stream().filter(t -> !t.done() && !t.due().isAfter(day)).toList();
    }

    public synchronized List<String> members() {
        return List.copyOf(members);
    }

    public synchronized boolean removeMember(String name) {
        return members.remove(name);
    }

    /** All tasks as CSV: the "Export all tasks" file. */
    public String csv() {
        StringBuilder out = new StringBuilder("id,list,title,assignee,due,done\n");
        for (Task t : all()) {
            out.append(t.id()).append(',').append(quote(t.list())).append(',').append(quote(t.title())).append(',')
               .append(quote(t.assignee())).append(',').append(t.due()).append(',').append(t.done()).append('\n');
        }
        return out.toString();
    }

    private static String quote(String s) {
        String v = s == null ? "" : s;
        // a cell that a spreadsheet would read as a formula is written as text
        if (!v.isEmpty() && "=+-@".indexOf(v.charAt(0)) >= 0) v = "'" + v;
        return '"' + v.replace("\"", "\"\"") + '"';
    }
}
