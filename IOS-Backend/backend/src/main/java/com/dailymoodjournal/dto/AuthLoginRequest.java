package com.dailymoodjournal.dto;

import com.fasterxml.jackson.annotation.JsonIgnoreProperties;
import jakarta.validation.constraints.Email;
import jakarta.validation.constraints.NotBlank;

@JsonIgnoreProperties(ignoreUnknown = true)
public record AuthLoginRequest(
        @NotBlank(message = "Email is required.")
        @Email(message = "Please enter a valid email address.")
        String email,

        @NotBlank(message = "Password is required.")
        String password,

        Boolean useHttpOnlyCookie
) {
    public AuthLoginRequest(String email, String password) {
        this(email, password, Boolean.FALSE);
    }
}
