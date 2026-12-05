from django.http import HttpResponse


def home(request):
    return HttpResponse("<h1>Django tourne dans Docker sur AWS EC2 !</h1>")
