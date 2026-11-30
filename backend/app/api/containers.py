"""容器 API。"""
from flask import Blueprint, make_response

from app.schemas.common import int_arg, parse_body
from app.schemas.storage import ContainerIn, ContainerMove, ContainerUpdate
from app.services import container_labels, container_service
from app.utils.responses import ok

bp = Blueprint("containers", __name__, url_prefix="/api")


@bp.get("/containers")
def list_containers():
    room_id = int_arg("room_id")
    if room_id:
        return ok(container_service.list_containers(room_id))
    from app.models import Container

    return ok([row.to_dict() for row in Container.query.order_by(Container.id.asc()).all()])


@bp.get("/containers/tree")
def container_tree():
    room_id = int_arg("room_id")
    if not room_id:
        return ok({"tree": []})
    return ok({"room_id": room_id, "tree": container_service.list_tree(room_id)})


@bp.post("/containers")
def create_container():
    body = parse_body(ContainerIn)
    return ok(container_service.create_container(body.model_dump()), status=201)


@bp.get("/containers/<int:container_id>")
def get_container(container_id: int):
    container = container_service.get_container(container_id)
    return ok(
        {
            **container.to_dict(),
            "path": container_service.container_path(container),
        }
    )


@bp.put("/containers/<int:container_id>")
def update_container(container_id: int):
    body = parse_body(ContainerUpdate)
    return ok(container_service.update_container(container_id, body.model_dump(exclude_unset=True)))


@bp.post("/containers/<int:container_id>/move")
def move_container(container_id: int):
    body = parse_body(ContainerMove)
    return ok(
        container_service.move_container(
            container_id, body.target_room_id, body.target_parent_id
        )
    )


@bp.delete("/containers/<int:container_id>")
def delete_container(container_id: int):
    container_service.delete_container(container_id)
    return ok({"deleted": True})


def _private(data):
    response = make_response(ok(data))
    response.headers["Cache-Control"] = "no-store"
    return response


@bp.get("/containers/<int:container_id>/label")
def label_status(container_id: int):
    return _private(container_labels.label_status(container_id))


@bp.post("/containers/<int:container_id>/label")
def create_label(container_id: int):
    return _private(container_labels.label_status(container_id, create=True))


@bp.delete("/containers/<int:container_id>/label")
def delete_label(container_id: int):
    container_labels.delete_label(container_id)
    return _private({"deleted": True})


@bp.get("/container-labels/<key>")
def view_label(key: str):
    page = max(1, min(1_000_000, int_arg("page", 1) or 1))
    return _private(container_labels.view_label(key, page))
