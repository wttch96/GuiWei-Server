"""API 蓝图注册。"""
from app.api import (
    ai,
    auth,
    categories,
    containers,
    health,
    ios_releases,
    items,
    logs,
    photos,
    rooms,
    search,
    stats,
    tags,
    tunnel,
    weather,
)


def register_blueprints(app) -> None:
    for module in (
        health,
        ios_releases,
        auth,
        rooms,
        containers,
        items,
        categories,
        tags,
        photos,
        ai,
        stats,
        tunnel,
        logs,
        search,
        weather,
    ):
        app.register_blueprint(module.bp)
