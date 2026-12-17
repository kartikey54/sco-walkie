# Walkie on InterSystems Supply Chain Orchestrator Community Edition
ARG IMAGE=containers.intersystems.com/intersystems/supplychainorchestrator-community:2026.1-1.7.3
FROM $IMAGE

# Model settings baked into the production at build time (change later on the Walkie.LLM item)
ARG WALKIE_LLM_PROVIDER=ollama
ARG WALKIE_LLM_URL=http://ollama:11434
ARG WALKIE_LLM_MODEL=qwen3:1.7b
ARG WALKIE_PLANNER=auto
ENV WALKIE_LLM_PROVIDER=$WALKIE_LLM_PROVIDER WALKIE_LLM_URL=$WALKIE_LLM_URL WALKIE_LLM_MODEL=$WALKIE_LLM_MODEL WALKIE_PLANNER=$WALKIE_PLANNER

WORKDIR /home/irisowner/walkie
COPY --chown=irisowner:irisowner . .

# ONNX runtime + tokenizers for the sentence-embedding model (numpy is already in the image)
RUN python3 -m pip install --quiet --no-cache-dir --no-deps --target /usr/irissys/mgr/python -r python-requirements.txt

# Start IRIS once at build time: install IPM, then install this module with IPM (downloads and
# loads the contest data, loads the Walkie dataset, downloads the embedding model, builds the
# vector index, adds the production items, refreshes humidity, builds cubes, registers KPIs)
# and run the unit tests.
RUN iris start IRIS \
 && iris session IRIS < iris.script \
 && iris stop IRIS quietly

# Online demo (InterSystems Developer Cloud runs this one image on port 52773): the IRIS
# web server serves only /walkie/, and DEMO_MODE=1 replaces the default passwords. See demo/.
USER root
RUN cp /home/irisowner/walkie/demo/httpd-local.conf /usr/irissys/httpd/conf/httpd-local.conf \
 && chown irisowner:irisowner /usr/irissys/httpd/conf/httpd-local.conf \
 && chmod +x /home/irisowner/walkie/demo/start.sh /home/irisowner/walkie/demo/after-start.sh
USER irisowner
ENTRYPOINT ["/tini", "--", "/home/irisowner/walkie/demo/start.sh"]
