"""Handler de exemplo do servico notifications (integracao proxy do API Gateway)."""

import json
import logging
import os

logger = logging.getLogger()
logger.setLevel(os.environ.get("LOG_LEVEL", "INFO"))


def lambda_handler(event, context):
    method = event.get("httpMethod", "GET")
    path = event.get("path", "/")
    logger.info("requisicao recebida: %s %s", method, path)

    body = {
        "service": "notifications",
        "environment": os.environ.get("ENVIRONMENT", "unknown"),
        "method": method,
        "path": path,
        "status": "ok",
    }

    return {
        "statusCode": 200,
        "headers": {"Content-Type": "application/json"},
        "body": json.dumps(body),
    }
