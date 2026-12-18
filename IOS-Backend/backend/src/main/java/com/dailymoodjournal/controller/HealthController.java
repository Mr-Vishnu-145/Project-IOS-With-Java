package com.dailymoodjournal.controller;

import java.util.Map;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RestController;

/**
 * Lightweight zero-dependency liveness endpoint that does not wake serverless PostgreSQL on probes
 * and reveals no environment, credential, or user details.
 */
@RestController
public class HealthController {

    @GetMapping({"/health", "/api/health"})
    public Map<String, String> health() {
        return Map.of("status", "UP");
    }
}
