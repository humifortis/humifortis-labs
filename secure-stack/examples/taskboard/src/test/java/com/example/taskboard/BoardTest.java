package com.example.taskboard;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;

import java.time.LocalDate;
import org.junit.jupiter.api.Test;

class BoardTest {

    @Test
    void dueTasksAreOpenAndDueByTheDay() {
        Board board = new Board();
        LocalDate tomorrow = LocalDate.now().plusDays(1);
        assertTrue(board.dueBy(tomorrow).stream().allMatch(t -> !t.done() && !t.due().isAfter(tomorrow)));
        long id = board.dueBy(tomorrow).getFirst().id();
        board.complete(id);
        assertTrue(board.dueBy(tomorrow).stream().noneMatch(t -> t.id() == id));
    }

    @Test
    void theExportCannotCarryASpreadsheetFormula() {
        Board board = new Board();
        board.add("Later", "=HYPERLINK(\"http://example.com\")", "bob", LocalDate.now());
        assertTrue(board.csv().contains("\"'=HYPERLINK(\"\"http://example.com\"\")\""));
    }

    @Test
    void aTaskNeedsAKnownListAndATitle() {
        Board board = new Board();
        assertThrows(IllegalArgumentException.class, () -> board.add("Nowhere", "x", "bob", LocalDate.now()));
        assertThrows(IllegalArgumentException.class, () -> board.add("Later", " ", "bob", LocalDate.now()));
    }

    @Test
    void remindersAreCounted() {
        Board board = new Board();
        long id = board.all().getFirst().id();
        board.remind(id);
        assertEquals(1, board.remind(id).orElseThrow().reminders() - 1);
    }
}
