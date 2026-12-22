package com.dailymoodjournal.ai.controller;

import com.dailymoodjournal.ai.dto.AiFeedbackRequest;
import com.dailymoodjournal.ai.dto.AiFeedbackResponse;
import com.dailymoodjournal.ai.service.AiFeedbackService;
import com.dailymoodjournal.security.CurrentUserProvider;
import jakarta.validation.Valid;
import org.springframework.http.HttpStatus;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequestMapping("/api/ai/feedback")
public class AiFeedbackController {

    private final AiFeedbackService feedbackService;
    private final CurrentUserProvider currentUserProvider;

    public AiFeedbackController(
            AiFeedbackService feedbackService,
            CurrentUserProvider currentUserProvider
    ) {
        this.feedbackService = feedbackService;
        this.currentUserProvider = currentUserProvider;
    }

    @PostMapping
    @ResponseStatus(HttpStatus.CREATED)
    public AiFeedbackResponse submitFeedback(@Valid @RequestBody AiFeedbackRequest request) {
        return feedbackService.submitFeedback(currentUserProvider.requireCurrentUser(), request);
    }
}
