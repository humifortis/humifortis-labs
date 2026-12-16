package com.example.taskboard;

import java.time.LocalDate;
import java.util.List;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

/**
 * The REST API, used by the reminder bot with its client ID and secret (client credentials) and by signed-in users' tokens.
 * Who may call what is in {@link SecurityConfig#api}.
 */
@RestController
@RequestMapping("/api/tasks")
public class ApiController {

    private final Board board;

    public ApiController(Board board) {
        this.board = board;
    }

    @GetMapping
    List<Board.Task> all() {
        return board.all();
    }

    /** Open tasks due by tomorrow. */
    @GetMapping("/due")
    List<Board.Task> due() {
        return board.dueBy(LocalDate.now().plusDays(1));
    }

    /** The bot reminded the assignee: counted on the task. */
    @PostMapping("/{id}/reminders")
    ResponseEntity<Board.Task> remind(@PathVariable long id) {
        return board.remind(id).map(ResponseEntity::ok).orElseGet(() -> ResponseEntity.notFound().build());
    }
}
