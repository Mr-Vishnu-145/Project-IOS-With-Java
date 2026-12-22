package com.dailymoodjournal.ai.config;

import java.net.http.HttpClient;
import java.time.Duration;
import org.springframework.boot.context.properties.EnableConfigurationProperties;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.http.client.JdkClientHttpRequestFactory;
import org.springframework.web.client.RestClient;

@Configuration
@EnableConfigurationProperties(DifyProperties.class)
public class AiHttpClientConfig {

    @Bean(name = "difyRestClient")
    public RestClient difyRestClient(RestClient.Builder builder, DifyProperties properties) {
        int timeoutMs = Math.max(1000, properties.getDify().getTimeoutMs());
        int connectTimeoutMs = Math.min(10_000, timeoutMs);

        HttpClient httpClient = HttpClient.newBuilder()
                .connectTimeout(Duration.ofMillis(connectTimeoutMs))
                .build();

        JdkClientHttpRequestFactory requestFactory = new JdkClientHttpRequestFactory(httpClient);
        requestFactory.setReadTimeout(Duration.ofMillis(timeoutMs));

        return builder
                .requestFactory(requestFactory)
                .build();
    }
}
