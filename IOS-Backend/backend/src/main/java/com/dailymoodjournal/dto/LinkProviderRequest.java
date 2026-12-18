package com.dailymoodjournal.dto;

import com.fasterxml.jackson.annotation.JsonIgnoreProperties;
import jakarta.validation.constraints.NotBlank;

@JsonIgnoreProperties(ignoreUnknown = true)
public record LinkProviderRequest(
        @NotBlank(message = "Firebase ID token is required.")
        String idToken,

        String currentPassword
) {
    public LinkProviderRequest(String idToken) {
        this(idToken, null);
    }
}
