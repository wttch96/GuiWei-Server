from datetime import timezone
from typing import Literal

from pydantic import AwareDatetime, ConfigDict, Field, field_validator

from app.models.base import utcnow
from app.schemas.common import APIModel


class AuthInput(APIModel):
    model_config = ConfigDict(str_strip_whitespace=False)


class LoginIn(AuthInput):
    username: str = Field(min_length=1, max_length=64)
    password: str = Field(min_length=1, max_length=128)


class AccountProfileIn(APIModel):
    username: str = Field(min_length=1, max_length=64)
    nickname: str = Field(default="", max_length=64)
    household_role: Literal["", "男主人", "女主人", "家庭成员"] = ""


class CreateMemberIn(AccountProfileIn, AuthInput):
    password: str = Field(min_length=1, max_length=128)


class UpdateNicknameIn(APIModel):
    nickname: str = Field(max_length=64)


class SetAccountStatusIn(APIModel):
    disabled_until: AwareDatetime | None

    @field_validator("disabled_until")
    @classmethod
    def validate_until(cls, value):
        if value is None:
            return None
        if value <= utcnow():
            raise ValueError("停用截止时间须晚于当前时间")
        return value.astimezone(timezone.utc)


class ChangePasswordIn(AuthInput):
    old_password: str = Field(min_length=1, max_length=128)
    new_password: str = Field(min_length=1, max_length=128)
