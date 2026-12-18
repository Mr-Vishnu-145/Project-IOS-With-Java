package com.dailymoodjournal.dto;

import com.fasterxml.jackson.annotation.JsonIgnoreProperties;
import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Size;

@JsonIgnoreProperties(ignoreUnknown = true)
public record PasskeyRegistrationRequest(
        @NotBlank(message = "Passkey credentialId is required.")
        @Size(max = 255, message = "credentialId must be 255 characters or fewer.")
        String credentialId,

        @NotBlank(message = "Passkey publicKey is required.")
        @Size(max = 4096, message = "publicKey exceeds maximum allowed length.")
        String publicKey,

        @Min(value = 0, message = "signCount must be zero or positive.")
        Long signCount,

        @Size(max = 120, message = "deviceName must be 120 characters or fewer.")
        String deviceName
) {
}
