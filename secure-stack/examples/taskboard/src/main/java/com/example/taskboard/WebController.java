package com.example.taskboard;

import jakarta.servlet.http.HttpSession;
import java.time.Instant;
import java.time.LocalDate;
import java.util.Set;
import org.springframework.http.HttpHeaders;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.oauth2.core.oidc.user.OidcUser;
import org.springframework.stereotype.Controller;
import org.springframework.ui.Model;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.servlet.mvc.support.RedirectAttributes;

/** The board's pages. Each action checks the role Keycloak gave; the two sensitive ones also ask for MFA again. */
@Controller
public class WebController {

    private final Board board;

    public WebController(Board board) {
        this.board = board;
    }

    /** The roles Taskboard knows: viewer reads, member edits, admin exports and manages the team. */
    private static final Set<String> TASKBOARD_ROLES = Set.of("viewer", "member", "admin");

    @GetMapping("/")
    String board(@AuthenticationPrincipal OidcUser user, Model model) {
        Set<String> roles = KeycloakRoles.of(user.getIdToken().getClaims());
        model.addAttribute("user", user.getPreferredUsername());
        // Taskboard's own roles only: the realm gives every user Keycloak's default roles too
        model.addAttribute("roles", roles.stream().filter(TASKBOARD_ROLES::contains).sorted().toList());
        model.addAttribute("canEdit", roles.contains("member") || roles.contains("admin"));
        model.addAttribute("isAdmin", roles.contains("admin"));
        model.addAttribute("lists", Board.LISTS);
        model.addAttribute("tasks", board.all());
        model.addAttribute("members", board.members());
        return "board";
    }

    @PostMapping("/tasks")
    String add(@AuthenticationPrincipal OidcUser user, @RequestParam String list, @RequestParam String title,
               @RequestParam(required = false) LocalDate due, RedirectAttributes flash) {
        if (!canEdit(user)) return denied(flash, "Only a member or an admin can add a task.");
        try {
            board.add(list, title, user.getPreferredUsername(), due == null ? LocalDate.now().plusDays(7) : due);
        } catch (IllegalArgumentException e) {
            flash.addFlashAttribute("error", "The task was not added: " + e.getMessage() + ".");
        }
        return "redirect:/";
    }

    @PostMapping("/tasks/{id}/done")
    String done(@AuthenticationPrincipal OidcUser user, @PathVariable long id, RedirectAttributes flash) {
        if (!canEdit(user)) return denied(flash, "Only a member or an admin can complete a task.");
        board.complete(id);
        return "redirect:/";
    }

    /** Sensitive: every task of the team leaves the app. Admins only, after MFA. */
    @GetMapping("/export")
    Object export(@AuthenticationPrincipal OidcUser user, HttpSession session, RedirectAttributes flash) {
        if (!isAdmin(user)) return denied(flash, "Only an admin can export the tasks.");
        if (!StepUp.satisfied(user, Instant.now())) return stepUp(session, "/export", flash);
        return ResponseEntity.ok()
                .header(HttpHeaders.CONTENT_DISPOSITION, "attachment; filename=\"taskboard-tasks.csv\"")
                .contentType(new MediaType("text", "csv"))
                .body(board.csv());
    }

    /** Sensitive: removes someone from the team. Admins only, after MFA. */
    @GetMapping("/members/{name}/remove")
    String confirmRemove(@AuthenticationPrincipal OidcUser user, @PathVariable String name, HttpSession session,
                         Model model, RedirectAttributes flash) {
        if (!isAdmin(user)) return denied(flash, "Only an admin can remove a member.");
        if (!StepUp.satisfied(user, Instant.now())) return stepUp(session, "/members/" + name + "/remove", flash);
        model.addAttribute("name", name);
        return "remove";
    }

    @PostMapping("/members/{name}/remove")
    String remove(@AuthenticationPrincipal OidcUser user, @PathVariable String name, RedirectAttributes flash) {
        if (!isAdmin(user)) return denied(flash, "Only an admin can remove a member.");
        if (!StepUp.satisfied(user, Instant.now())) return denied(flash, "Confirm with MFA first.");
        flash.addFlashAttribute("info", board.removeMember(name) ? name + " was removed from the team." : name + " is not a member.");
        return "redirect:/";
    }

    @GetMapping("/signed-out")
    String signedOut() {
        return "signed-out";
    }

    private static String stepUp(HttpSession session, String returnTo, RedirectAttributes flash) {
        String target = StepUp.require(session, returnTo);
        if (target != null) return "redirect:" + target;
        return denied(flash, "This action needs MFA, and it was not completed. Try again, or ask your admin.");
    }

    private static String denied(RedirectAttributes flash, String message) {
        flash.addFlashAttribute("error", message);
        return "redirect:/";
    }

    private static boolean canEdit(OidcUser user) {
        Set<String> roles = KeycloakRoles.of(user.getIdToken().getClaims());
        return roles.contains("member") || roles.contains("admin");
    }

    private static boolean isAdmin(OidcUser user) {
        return KeycloakRoles.of(user.getIdToken().getClaims()).contains("admin");
    }
}
