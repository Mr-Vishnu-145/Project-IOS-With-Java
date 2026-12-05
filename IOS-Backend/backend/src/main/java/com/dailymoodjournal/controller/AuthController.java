package com.dailymoodjournal.controller;

import com.dailymoodjournal.dto.AuthLoginRequest;
import com.dailymoodjournal.dto.AuthRegisterRequest;
import com.dailymoodjournal.dto.AuthResponse;
import com.dailymoodjournal.dto.UserProfileResponse;
import com.dailymoodjournal.security.CurrentUserProvider;
import com.dailymoodjournal.service.AuthService;
import jakarta.validation.Valid;
import org.springframework.http.HttpStatus;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequestMapping("/api/auth")
public class AuthController {

    private final AuthService authService;
    private final CurrentUserProvider currentUserProvider;

    public AuthController(AuthService authService, CurrentUserProvider currentUserProvider) {
        this.authService = authService;
        this.currentUserProvider = currentUserProvider;
    }

    @PostMapping("/register")
    @ResponseStatus(HttpStatus.CREATED)
    public AuthResponse register(@Valid @RequestBody AuthRegisterRequest request) {
        return authService.register(request);
    }

    @PostMapping("/login")
    public AuthResponse login(@Valid @RequestBody AuthLoginRequest request) {
        return authService.login(request);
    }

    @PostMapping("/logout")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void logout() {
        authService.logout(currentUserProvider.requireCurrentUser());
    }

    @GetMapping("/me")
    public UserProfileResponse me() {
        return authService.getProfile(currentUserProvider.requireCurrentUser());
    }
}

