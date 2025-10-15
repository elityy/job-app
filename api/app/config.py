from pydantic_settings import BaseSettings

class Settings(BaseSettings):
    app_env: str = "dev"
    app_debug: bool = True
    app_secret_key: str

    db_host: str
    db_port: int = 5432
    db_user: str
    db_password: str
    db_name: str

    redis_url: str

    cors_origins: str = "http://localhost:8501,http://localhost:8000"
    sentry_dsn: str | None = None

    jwt_secret: str
    stripe_secret_key: str | None = None
    stripe_webhook_secret: str | None = None

    class Config:
        env_file = ".env"
        case_sensitive = False

settings = Settings()
