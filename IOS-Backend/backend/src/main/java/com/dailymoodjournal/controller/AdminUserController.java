package com.dailymoodjournal.controller;

import com.dailymoodjournal.dto.AdminUserDto;
import com.dailymoodjournal.dto.AdminUserStatusRequest;
import com.dailymoodjournal.dto.PageResponse;
import com.dailymoodjournal.model.AccountStatus;
import com.dailymoodjournal.model.Role;
import com.dailymoodjournal.security.CurrentUserProvider;
import com.dailymoodjournal.service.AdminUserService;
import jakarta.validation.Valid;
import org.springframework.http.HttpStatus;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PatchMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequestMapping("/api/admin/users")
@PreAuthorize("hasRole('ADMIN')")
public class AdminUserController {

    private final AdminUserService adminUserService;
    private final CurrentUserProvider currentUserProvider;

    public AdminUserController(AdminUserService adminUserService, CurrentUserProvider currentUserProvider) {
        this.adminUserService = adminUserService;
        this.currentUserProvider = currentUserProvider;
    }

    @GetMapping
    public PageResponse<AdminUserDto> listUsers(
            @RequestParam(required = false) String query,
            @RequestParam(required = false) String status,
            @RequestParam(required = false) String role,
            @RequestParam(defaultValue = "0") int page,
            @RequestParam(defaultValue = "10") int size
    ) {
        AccountStatus parsedStatus = (status != null && !status.isBlank())
                ? AccountStatus.valueOf(status.trim().toUpperCase())
                : null;
        Role parsedRole = (role != null && !role.isBlank())
                ? Role.valueOf(role.trim().toUpperCase())
                : null;
        return adminUserService.listUsers(query, parsedStatus, parsedRole, page, size);
    }

    @PatchMapping("/{id}/status")
    public AdminUserDto updateUserStatus(
            @PathVariable String id,
            @Valid @RequestBody AdminUserStatusRequest request
    ) {
        return adminUserService.updateUserStatus(id, request, currentUserProvider.requireCurrentUser());
    }

    @DeleteMapping("/{id}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void deleteUser(@PathVariable String id) {
        adminUserService.deleteUser(id, currentUserProvider.requireCurrentUser());
    }
}

