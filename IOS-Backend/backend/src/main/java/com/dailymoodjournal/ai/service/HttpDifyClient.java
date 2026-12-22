package com.dailymoodjournal.ai.service;

import com.dailymoodjournal.ai.config.DifyProperties;
import com.dailymoodjournal.ai.dto.DifyChatRequest;
import com.dailymoodjournal.ai.dto.DifyChatResponse;
import com.dailymoodjournal.exception.ServiceUnavailableException;
import com.dailymoodjournal.exception.TooManyRequestsException;
import com.dailymoodjournal.exception.ValidationException;
import java.util.Map;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Qualifier;
import org.springframework.http.HttpHeaders;
import org.springframework.http.HttpStatusCode;
import org.springframework.http.MediaType;
import org.springframework.stereotype.Service;
import org.springframework.web.client.ResourceAccessException;
import org.springframework.web.client.RestClient;
import org.springframework.web.client.RestClientException;
import org.springframework.web.client.RestClientResponseException;

@Service
public class HttpDifyClient implements DifyClient {

    private static final Logger log = LoggerFactory.getLogger(HttpDifyClient.class);

    private final RestClient restClient;
    private final DifyProperties properties;

    public HttpDifyClient(
            @Qualifier("difyRestClient") RestClient restClient,
            DifyProperties properties
    ) {
        this.restClient = restClient;
        this.properties = properties;
    }

    @Override
    public DifyChatResponse sendChatMessage(
            String userId,
            String query,
            String difyConversationId,
            Map<String, Object> inputs
    ) {
        if (!properties.isEnabled()) {
            throw new ServiceUnavailableException("AI assistant features are currently disabled.");
        }
        String apiKey = properties.getDify().getApiKey() != null
                ? properties.getDify().getApiKey().trim()
                : "";
        if (apiKey.isEmpty()) {
            throw new ServiceUnavailableException("AI assistant provider credentials are not configured.");
        }

        String baseUrl = normalizeBaseUrl(properties.getDify().getBaseUrl());
        String endpoint = baseUrl + "/chat-messages";

        DifyChatRequest payload = new DifyChatRequest(
                inputs != null ? inputs : Map.of(),
                query,
                "blocking",
                (difyConversationId != null && !difyConversationId.isBlank()) ? difyConversationId : null,
                "ios-user-" + userId
        );

        try {
            DifyChatResponse response = restClient.post()
                    .uri(endpoint)
                    .header(HttpHeaders.AUTHORIZATION, "Bearer " + apiKey)
                    .contentType(MediaType.APPLICATION_JSON)
                    .accept(MediaType.APPLICATION_JSON)
                    .body(payload)
                    .retrieve()
                    .body(DifyChatResponse.class);

            if (response == null || response.answer() == null || response.answer().isBlank()) {
                log.warn("Dify returned an empty or malformed response for userId={}", userId);
                throw new ServiceUnavailableException(
                        "The AI assistant returned an incomplete response. Please try again.");
            }
            return response;
        } catch (RestClientResponseException ex) {
            throw translateHttpError(ex.getStatusCode(), userId);
        } catch (ResourceAccessException ex) {
            log.warn("Dify network or timeout failure for userId={}: {}", userId, ex.getClass().getSimpleName());
            throw new ServiceUnavailableException(
                    "The AI assistant timed out or is temporarily unreachable. Please try again shortly.");
        } catch (RestClientException ex) {
            log.warn("Dify client deserialization or transport failure for userId={}: {}",
                    userId, ex.getClass().getSimpleName());
            throw new ServiceUnavailableException(
                    "The AI assistant could not process the response right now. Please try again later.");
        }
    }

    private RuntimeException translateHttpError(HttpStatusCode status, String userId) {
        int code = status.value();
        log.warn("Dify API responded with HTTP status={} for userId={}", code, userId);

        if (code == 400) {
            return new ValidationException("The AI request could not be processed. Please adjust your input and retry.");
        }
        if (code == 429) {
            return new TooManyRequestsException(
                    "The AI provider rate limit or quota was reached. Please wait a moment before trying again.");
        }
        if (code == 401 || code == 403) {
            return new ServiceUnavailableException(
                    "AI provider authentication failed. Please contact the administrator.");
        }
        if (code == 404) {
            return new ServiceUnavailableException(
                    "The AI conversation context could not be resumed. Please start a new conversation.");
        }
        if (code == 408 || code == 504) {
            return new ServiceUnavailableException(
                    "The AI assistant timed out while generating a reply. Please try again.");
        }
        return new ServiceUnavailableException(
                "The AI assistant is temporarily unavailable. Please try again shortly.");
    }

    private String normalizeBaseUrl(String raw) {
        if (raw == null || raw.isBlank()) {
            return "https://api.dify.ai/v1";
        }
        String trimmed = raw.trim();
        while (trimmed.endsWith("/")) {
            trimmed = trimmed.substring(0, trimmed.length() - 1);
        }
        return trimmed;
    }
}
