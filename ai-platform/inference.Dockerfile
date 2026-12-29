FROM ghcr.io/ggml-org/llama.cpp:server
COPY models/qwen2.5-0.5b-q4_k_m.gguf /models/model.gguf
EXPOSE 8080
CMD ["--host", "0.0.0.0", "--port", "8080", "-m", "/models/model.gguf", \
     "--ctx-size", "2048", "--threads", "2", "--metrics"]
