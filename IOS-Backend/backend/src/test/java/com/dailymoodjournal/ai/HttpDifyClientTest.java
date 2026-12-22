package com.dailymoodjournal.ai;

import com.dailymoodjournal.ai.config.DifyProperties;
import com.dailymoodjournal.ai.dto.DifyChatResponse;
import com.dailymoodjournal.ai.service.HttpDifyClient;
import com.dailymoodjournal.exception.ServiceUnavailableException;
import com.dailymoodjournal.exception.TooManyRequestsException;
import com.dailymoodjournal.exception.ValidationException;
import java.net.SocketTimeoutException;
import java.util.Map;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.http.HttpHeaders;
import org.springframework.http.HttpMethod;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.test.web.client.MockRestServiceServer;
import org.springframework.web.client.RestClient;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.springframework.test.web.client.match.MockRestRequestMatchers.header;
import static org.springframework.test.web.client.match.MockRestRequestMatchers.jsonPath;
import static org.springframework.test.web.client.match.MockRestRequestMatchers.method;
import static org.springframework.test.web.client.match.MockRestRequestMatchers.requestTo;
import static org.springframework.test.web.client.response.MockRestResponseCreators.withException;
import static org.springframework.test.web.client.response.MockRestResponseCreators.withStatus;
import static org.springframework.test.web.client.response.MockRestResponseCreators.withSuccess;

class HttpDifyClientTest {

    private MockRestServiceServer mockServer;
    private DifyProperties properties;
    private HttpDifyClient difyClient;

    @BeforeEach
    void setup() {
        RestClient.Builder builder = RestClient.builder();
        mockServer = MockRestServiceServer.bindTo(builder).build();

        properties = new DifyProperties();
        properties.setEnabled(true);
        properties.getDify().setBaseUrl("https://api.dify.test/v1");
        properties.getDify().setApiKey("test-only-dummy-dify-key");
        properties.getDify().setTimeoutMs(5000);

        difyClient = new HttpDifyClient(builder.build(), properties);
    }

    @Test
    void sendsNewConversationAndContinuesExistingConversation() {
        mockServer.expect(requestTo("https://api.dify.test/v1/chat-messages"))
                .andExpect(method(HttpMethod.POST))
                .andExpect(header(HttpHeaders.AUTHORIZATION, "Bearer test-only-dummy-dify-key"))
                .andExpect(jsonPath("$.query").value("Help me build a morning routine"))
                .andExpect(jsonPath("$.response_mode").value("blocking"))
                .andExpect(jsonPath("$.conversation_id").doesNotExist())
                .andExpect(jsonPath("$.user").value("ios-user-u1"))
                .andRespond(withSuccess("""
                        {
                          "message_id": "dify-msg-1",
                          "conversation_id": "dify-conv-1",
                          "mode": "chat",
                          "answer": "Start with 10 minutes of sunlight and journaling.",
                          "metadata": {
                            "usage": {
                              "prompt_tokens": 25,
                              "completion_tokens": 14,
                              "total_tokens": 39,
                              "model": "llama-3.3-70b-versatile"
                            }
                          }
                        }
                        """, MediaType.APPLICATION_JSON));

        DifyChatResponse first = difyClient.sendChatMessage(
                "u1", "Help me build a morning routine", null, Map.of("task_mode", "personal_growth_chat"));
        assertEquals("dify-conv-1", first.conversationId());
        assertEquals("Start with 10 minutes of sunlight and journaling.", first.answer());
        assertNotNull(first.metadata());
        assertEquals(25, first.metadata().usage().promptTokens());
        mockServer.verify();
        mockServer.reset();

        mockServer.expect(requestTo("https://api.dify.test/v1/chat-messages"))
                .andExpect(method(HttpMethod.POST))
                .andExpect(jsonPath("$.conversation_id").value("dify-conv-1"))
                .andRespond(withSuccess("""
                        {
                          "message_id": "dify-msg-2",
                          "conversation_id": "dify-conv-1",
                          "answer": "Keep it consistent for 7 days."
                        }
                        """, MediaType.APPLICATION_JSON));

        DifyChatResponse second = difyClient.sendChatMessage(
                "u1", "What next?", "dify-conv-1", Map.of());
        assertEquals("Keep it consistent for 7 days.", second.answer());
        assertNull(second.metadata());
        mockServer.verify();
    }

    @Test
    void translatesProviderErrorsSafelyWithoutLeakingApiKey() {
        // 401 Invalid key
        mockServer.expect(requestTo("https://api.dify.test/v1/chat-messages"))
                .andRespond(withStatus(HttpStatus.UNAUTHORIZED).body("{\"message\":\"invalid token\"}"));
        ServiceUnavailableException unauthEx = assertThrows(ServiceUnavailableException.class,
                () -> difyClient.sendChatMessage("u1", "hi", null, Map.of()));
        assertFalse(unauthEx.getMessage().contains("test-only-dummy-dify-key"));
        mockServer.verify();
        mockServer.reset();

        // 429 Quota exceeded
        mockServer.expect(requestTo("https://api.dify.test/v1/chat-messages"))
                .andRespond(withStatus(HttpStatus.TOO_MANY_REQUESTS));
        assertThrows(TooManyRequestsException.class,
                () -> difyClient.sendChatMessage("u1", "hi", null, Map.of()));
        mockServer.verify();
        mockServer.reset();

        // 503 Provider unavailable
        mockServer.expect(requestTo("https://api.dify.test/v1/chat-messages"))
                .andRespond(withStatus(HttpStatus.SERVICE_UNAVAILABLE));
        assertThrows(ServiceUnavailableException.class,
                () -> difyClient.sendChatMessage("u1", "hi", null, Map.of()));
        mockServer.verify();
        mockServer.reset();

        // 400 Bad request
        mockServer.expect(requestTo("https://api.dify.test/v1/chat-messages"))
                .andRespond(withStatus(HttpStatus.BAD_REQUEST));
        assertThrows(ValidationException.class,
                () -> difyClient.sendChatMessage("u1", "hi", null, Map.of()));
        mockServer.verify();
        mockServer.reset();

        // Socket timeout
        mockServer.expect(requestTo("https://api.dify.test/v1/chat-messages"))
                .andRespond(withException(new SocketTimeoutException("Read timed out")));
        assertThrows(ServiceUnavailableException.class,
                () -> difyClient.sendChatMessage("u1", "hi", null, Map.of()));
        mockServer.verify();
        mockServer.reset();

        // Blank/invalid answer
        mockServer.expect(requestTo("https://api.dify.test/v1/chat-messages"))
                .andRespond(withSuccess("{\"message_id\":\"m1\",\"conversation_id\":\"c1\",\"answer\":\"   \"}",
                        MediaType.APPLICATION_JSON));
        assertThrows(ServiceUnavailableException.class,
                () -> difyClient.sendChatMessage("u1", "hi", null, Map.of()));
        mockServer.verify();
    }

    @Test
    void validatesStartupPropertiesOnlyWhenAiIsEnabled() {
        DifyProperties disabled = new DifyProperties();
        disabled.setEnabled(false);
        disabled.getDify().setApiKey("");
        disabled.validateWhenEnabled();

        DifyProperties enabledMissingKey = new DifyProperties();
        enabledMissingKey.setEnabled(true);
        enabledMissingKey.getDify().setApiKey(" ");
        assertThrows(IllegalStateException.class, enabledMissingKey::validateWhenEnabled);

        DifyProperties enabledBadUrl = new DifyProperties();
        enabledBadUrl.setEnabled(true);
        enabledBadUrl.getDify().setApiKey("valid-test-key");
        enabledBadUrl.getDify().setBaseUrl("ftp://invalid-scheme.local");
        assertThrows(IllegalStateException.class, enabledBadUrl::validateWhenEnabled);
    }
}
