from pydantic import ConfigDict, Field

from app.schemas.common import APIModel


class AuthInput(APIModel):
    model_config = ConfigDict(str_strip_whitespace=False)


class LoginIn(AuthInput):
    username: str = Field(min_length=1, max_length=64)
    password: str = Field(min_length=1, max_length=128)


class CreateMemberIn(AuthInput):
    username: str = Field(min_length=1, max_length=64)
    password: str = Field(min_length=1, max_length=128)


class ChangePasswordIn(AuthInput):
    old_password: str = Field(min_length=1, max_length=128)
    new_password: str = Field(min_length=1, max_length=128)
