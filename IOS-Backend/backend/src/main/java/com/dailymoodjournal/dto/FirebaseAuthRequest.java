package com.dailymoodjournal.dto;

import com.fasterxml.jackson.annotation.JsonIgnoreProperties;
import jakarta.validation.constraints.NotBlank;

@JsonIgnoreProperties(ignoreUnknown = true)
public record FirebaseAuthRequest(
        @NotBlank(message = "Firebase ID token is required.")
        String idToken,

        Boolean useHttpOnlyCookie
) {
    public FirebaseAuthRequest(String idToken) {
        this(idToken, Boolean.FALSE);
    }
}
