package com.dailymoodjournal.dto;

import com.fasterxml.jackson.annotation.JsonIgnoreProperties;
import jakarta.validation.constraints.Email;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Size;

@JsonIgnoreProperties(ignoreUnknown = true)
public record AuthRegisterRequest(
        @NotBlank(message = "Email is required.")
        @Email(message = "Please enter a valid email address.")
        @Size(max = 160, message = "Email must be 160 characters or fewer.")
        String email,

        @NotBlank(message = "Display name is required.")
        @Size(min = 2, max = 100, message = "Display name must be between 2 and 100 characters.")
        String displayName,

        @NotBlank(message = "Password is required.")
        @Size(min = 8, max = 100, message = "Password must be at least 8 characters.")
        String password,

        Boolean useHttpOnlyCookie
) {
    public AuthRegisterRequest(String email, String displayName, String password) {
        this(email, displayName, password, Boolean.FALSE);
    }
}
